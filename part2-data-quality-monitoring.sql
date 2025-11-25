
-- ============================================================
-- PART 2: DATA QUALITY TASK: Monitor the data metrics!
-- ============================================================

/* 
At each layer we are interested in monitoring different aspects. 
Bronze: test source data 
Silver: validate transformations
Gold: test business logic 

You can measure the quality of your data in Snowflake by using DMFs. 
*/

use role accountadmin;
grant execute data metric function on account to role governance_role;
grant database role snowflake.data_metric_user to role governance_role;
--grant create data metric function on governance_db.sch to role governance_role;  -- ERROR!
grant application role snowflake.DATA_QUALITY_MONITORING_ADMIN to role governance_role;
grant application role snowflake.DATA_QUALITY_MONITORING_LOOKUP to role governance_role; -- NEW?

-- Create a notification integration for email alerts
CREATE OR REPLACE NOTIFICATION INTEGRATION my_email_int
  TYPE=EMAIL
  ENABLED=TRUE
  ALLOWED_RECIPIENTS = ('your-email@example.com');

-- Grant usage of email integration to the governance role
GRANT USAGE ON INTEGRATION my_email_int TO ROLE governance_role;

-- Set the notification target for the database (each db can have its own integration)
USE ROLE governance_role;
ALTER DATABASE governance_db SET DATA_QUALITY_NOTIFICATION_TARGET = my_email_int;
ALTER DATABASE governance_db SET DATA_QUALITY_NOTIFICATION = TRUE;





USE ROLE governance_role;

-- *****************************************************************************************
-- Create Custom Data Metric Functions (DMFs)
-- *****************************************************************************************

-- Custom Row Count DMF
CREATE OR REPLACE DATA METRIC FUNCTION dmf_row_count(
  arg_t1 TABLE (arg_c1 VARCHAR))
RETURNS NUMBER AS
    'SELECT COUNT(*) FROM arg_t1';

-- Custom Freshness DMF
CREATE OR REPLACE DATA METRIC FUNCTION dmf_freshness(
  arg_t1 TABLE (arg_c1 TIMESTAMP_NTZ))
RETURNS NUMBER AS
  'SELECT DATEDIFF(SECONDS, MAX(arg_c1), CONVERT_TIMEZONE(\'UTC\', SNOWFLAKE.CORE.DATA_METRIC_SCHEDULED_TIME())::TIMESTAMP_NTZ) FROM arg_t1';


-- Custom Null Count DMF (String)
CREATE OR REPLACE DATA METRIC FUNCTION dmf_null_count(
  arg_t1 TABLE (arg_c1 VARCHAR))
RETURNS NUMBER AS
  'SELECT COUNT(*) FROM arg_t1 WHERE arg_c1 IS NULL';

-- Custom Null Count DMF (Number)
CREATE OR REPLACE DATA METRIC FUNCTION dmf_null_count_num(
  arg_t1 TABLE (arg_c1 NUMBER))
RETURNS NUMBER AS
  'SELECT COUNT(*) FROM arg_t1 WHERE arg_c1 IS NULL';

-- Custom Referential Check DMF
CREATE OR REPLACE DATA METRIC FUNCTION dmf_referential_check(
  arg_t1 TABLE (arg_c1 VARCHAR), arg_t2 TABLE (arg_c2 VARCHAR))
RETURNS NUMBER AS
 'SELECT COUNT(*) FROM arg_t1
  WHERE arg_c1 NOT IN (SELECT arg_c2 FROM arg_t2)';

-- Custom Volume Check DMF (String)
CREATE OR REPLACE DATA METRIC FUNCTION dmf_volume_check(
  arg_t1 TABLE (arg_c1 VARCHAR), arg_t2 TABLE (arg_c2 VARCHAR))
RETURNS NUMBER AS
  'SELECT ABS(
      (SELECT COUNT(*) FROM arg_t1) - (SELECT COUNT(*) FROM arg_t2)
    )';

-- Custom Volume Check DMF (Number)
CREATE OR REPLACE DATA METRIC FUNCTION dmf_volume_check_num(
  arg_t1 TABLE (arg_c1 NUMBER), arg_t2 TABLE (arg_c2 NUMBER))
RETURNS NUMBER AS
  'SELECT ABS(
      (SELECT COUNT(*) FROM arg_t1) - (SELECT COUNT(*) FROM arg_t2)
    )';







-- *****************************************************************************************
-- Assign Data Metric Functions (DMFs)
-- *****************************************************************************************

-- *****************************************************************************************
-- Monitor Bronze Layer
-- *****************************************************************************************


-- Set DMF schedule for BRONZE_ADMIN_ONLY_CLICKSTREAM_DATA. Could be a number of minutes or cron or 'TRIGGER_ON_CHANGES';
-- Note: Cannot currently use 'TRIGGER_ON_CHANGES' with Anomaly Detection

ALTER TABLE BRONZE_ADMIN_ONLY_CLICKSTREAM_DATA SET DATA_METRIC_SCHEDULE = '5 MINUTE';

-- Set DMF schedule for BRONZE_ADMIN_ONLY_CUSTOMER_ORDERS. Could be a number of minutes or cron or 'TRIGGER_ON_CHANGES';
ALTER TABLE BRONZE_ADMIN_ONLY_CLICKSTREAM_DATA SET DATA_METRIC_SCHEDULE = '5 MINUTE';

-- Turn on Anomaly Detection for Row Count and Freshness
ALTER TABLE BRONZE_ADMIN_ONLY_CLICKSTREAM_DATA 
ADD DATA METRIC FUNCTION 
  SNOWFLAKE.CORE.ROW_COUNT ON () ANOMALY_DETECTION = TRUE,
  SNOWFLAKE.CORE.FRESHNESS ON () ANOMALY_DETECTION = TRUE;

-- Turn on Custom DMFs with Expectations
ALTER TABLE BRONZE_ADMIN_ONLY_CLICKSTREAM_DATA 
ADD DATA METRIC FUNCTION 
  dmf_row_count ON (CUSTOMER_ID) Expectation Volume_Check (value > 0),
  dmf_null_count_num ON (ORDER_ID) Expectation Null_Check (value = 0),
  dmf_null_count ON (PLATFORM) Expectation Platform_Null_Check (value = 0);


-- Set DMF schedule for BRONZE_ADMIN_ONLY_CUSTOMER. Could be a number of minutes or cron or 'TRIGGER_ON_CHANGES';
ALTER TABLE BRONZE_ADMIN_ONLY_CUSTOMER SET DATA_METRIC_SCHEDULE = '5 MINUTE'; 

-- Turn on Anomaly Detection (PrPr!) for Row Count and Freshness
ALTER TABLE BRONZE_ADMIN_ONLY_CUSTOMER 
ADD DATA METRIC FUNCTION 
  SNOWFLAKE.CORE.ROW_COUNT ON () ANOMALY_DETECTION = TRUE , -- Row count (Volume)
  SNOWFLAKE.CORE.FRESHNESS ON () ANOMALY_DETECTION = TRUE   -- Freshness
;
-- Turn on Custom DMFs with Expectations
ALTER TABLE BRONZE_ADMIN_ONLY_CUSTOMER 
ADD DATA METRIC FUNCTION 
  dmf_row_count ON (CUSTOMER_ID) Expectation Volume_Check (value > 0),   -- Expect at least one row
  dmf_freshness ON (LOAD_TS_UTC) Expectation Freshness_Check (value < 300), 	-- Expect number of seconds since last update to be less than 5 minutes (300 seconds)
  dmf_null_count ON (CUSTOMER_ID) Expectation Null_Check (value = 0)  -- Expect no NULL values in CUSTOMER_ID
;
-- Set DMF schedule for BRONZE_ADMIN_ONLY_CUSTOMER_ORDERS. Could be a number of minutes or cron or 'TRIGGER_ON_CHANGES';
ALTER TABLE BRONZE_ADMIN_ONLY_CUSTOMER_ORDERS SET DATA_METRIC_SCHEDULE = '5 MINUTE';

-- Turn on Anomaly Detection (PrPr!) for Row Count and Freshness
ALTER TABLE BRONZE_ADMIN_ONLY_CUSTOMER_ORDERS 
ADD DATA METRIC FUNCTION 
  SNOWFLAKE.CORE.ROW_COUNT ON () ANOMALY_DETECTION = TRUE , -- Row count (Volume)
  SNOWFLAKE.CORE.FRESHNESS ON () ANOMALY_DETECTION = TRUE   -- Freshness
;
-- Turn on Custom DMFs with Expectations  
ALTER TABLE BRONZE_ADMIN_ONLY_CUSTOMER_ORDERS 
ADD DATA METRIC FUNCTION 
  dmf_row_count ON (CUSTOMER_ID) Expectation Volume_Check (value > 0),   -- Expect at least one row
  dmf_freshness ON (LOAD_TS_UTC) Expectation Freshness_Check (value < 300), 	-- Expect number of seconds since last update to be less than 5 minutes (300 seconds)
  dmf_null_count_num ON (ORDER_ID) Expectation Null_Check (value = 0)  -- Expect no NULL values in ORDER_ID
;
-- Expect all PAYMENT_TYPE values in BRONZE_ADMIN_ONLY_CUSTOMER_ORDERS to be in ('CREDIT_CARD', 'PAYPAL', 'BANK_TRANSFER')
ALTER TABLE BRONZE_ADMIN_ONLY_CUSTOMER_ORDERS 
  ADD DATA METRIC FUNCTION 
  SNOWFLAKE.CORE.ACCEPTED_VALUES
    ON (
      payment_type,
      payment_type -> payment_type IN ('CREDIT_CARD', 'PAYPAL', 'BANK_TRANSFER')
    ) Expectation Payment_Type_Check (value=0);

-- *****************************************************************************************
-- Monitoring Silver Layer
-- *****************************************************************************************

-- Set DMF schedule for SILVER_GOVERNED_CLICKSTREAM_DATA. Could be a number of minutes or cron or 'TRIGGER_ON_CHANGES';
ALTER VIEW SILVER_GOVERNED_CLICKSTREAM_DATA SET DATA_METRIC_SCHEDULE = '5 MINUTE';

-- Turn on Anomaly Detection (PrPr!) for Row Count and Freshness
ALTER VIEW SILVER_GOVERNED_CLICKSTREAM_DATA 
ADD DATA METRIC FUNCTION 
  dmf_volume_check ON (CUSTOMER_ID, TABLE (governance_db.sch.BRONZE_ADMIN_ONLY_CLICKSTREAM_DATA(CUSTOMER_ID))) Expectation NoDiff (value=0);
;

-- Set DMF schedule for SILVER_GOVERNED_CUSTOMER. Could be a number of minutes or cron or 'TRIGGER_ON_CHANGES';
ALTER TABLE SILVER_GOVERNED_CUSTOMER SET DATA_METRIC_SCHEDULE = '5 MINUTE';
-- Expect no difference between Bronze and Silver volume counts
ALTER TABLE SILVER_GOVERNED_CUSTOMER 
ADD DATA METRIC FUNCTION 
  dmf_volume_check ON (CUSTOMER_ID, TABLE (governance_db.sch.BRONZE_ADMIN_ONLY_CUSTOMER(CUSTOMER_ID))) Expectation NoDiff (value=0);
-- Note: Additional DMFs could be added here.

-- Set DMF schedule for SILVER_GOVERNED_CUSTOMER_ORDERS. Could be a number of minutes or cron or 'TRIGGER_ON_CHANGES';
ALTER TABLE SILVER_GOVERNED_CUSTOMER_ORDERS SET DATA_METRIC_SCHEDULE = '5 MINUTE';
-- Expect no difference between Bronze and Silver volume counts
ALTER TABLE SILVER_GOVERNED_CUSTOMER_ORDERS 
ADD DATA METRIC FUNCTION 
  dmf_volume_check_num ON (ORDER_ID, TABLE (governance_db.sch.BRONZE_ADMIN_ONLY_CUSTOMER_ORDERS(ORDER_ID))) Expectation NoDiff (value=0);

-- Expect all CUSTOMER_ID values in SILVER_GOVERNED_CUSTOMER_ORDERS to be in SILVER_GOVERNED_CUSTOMER
ALTER TABLE SILVER_GOVERNED_CUSTOMER_ORDERS 
ADD DATA METRIC FUNCTION 
  dmf_referential_check ON (CUSTOMER_ID, TABLE (governance_db.sch.SILVER_GOVERNED_CUSTOMER(CUSTOMER_ID))) Expectation FK_Check (value=0);

-- Note: Additional DMFs could be added here.


-- *****************************************************************************************
-- Add Test Data and see DMF results
-- *****************************************************************************************

SET CURR_TS = SYSDATE();

-- Insert some data to test the DMFs with current timestamp
INSERT INTO BRONZE_ADMIN_ONLY_CUSTOMER VALUES
    ('C1001', 'John', 'Doe', '123 Elm St', 'CA', 'San Francisco', '94105', '123-456-7890', 'john.doe@email.com', '111-22-3333', '1985-04-12', 'Engineer', '4111111111111111', 'Acme Inc.', 'Y', $CURR_TS),
    ('C1002', 'Jane', 'Smith', NULL, 'CA', 'Los Angeles', '90001', NULL, 'jane.smith@email.com', NULL, '1990/07/25', 'Manager', '5500000000000004', 'Globex', 'N', $CURR_TS),
    ('C1003', 'Mike', 'Brown', '456 Oak St', 'NV', 'Las Vegas', '89101', '9999999999', 'mike.brown.com', '123-45-6789', 'bad-date', 'Analyst', '4000000000000002', NULL, 'Y', $CURR_TS),
    ('C1004', 'Anna', 'Lee', '789 Pine St', 'WA', 'Seattle', '98101', '206-555-1234', 'anna.lee@email.com', '222-33-4444', '1988-11-05', 'Designer', '340000000000009', 'Innotech', 'Y', $CURR_TS);

-- Insert some data to test the DMFs with current timestamp
INSERT INTO BRONZE_ADMIN_ONLY_CUSTOMER_ORDERS VALUES
    ('C1001', 1, 1, 9, 2025, 100, 8.25, 108.25, 'CREDIT_CARD', $CURR_TS),
    ('C1002', 2, 2, 9, 2025, 200, NULL, 200, 'PAYPAL', $CURR_TS),
    ('C1002', 3, 3, 9, 2025, 300, 60, 360, 'BANK_TRANSFER', $CURR_TS),
    ('C1003', 4, NULL, 9, 2025, -50, 5, -45, 'CREDIT_CARD', $CURR_TS),
    ('C1004', 5, 4, 9, 2025, 150, 12, 162, 'PAYPAL', $CURR_TS),
    ('C1001', 6, 5, 9, 2025, 250, 20, 270, 'CREDIT_CARD', $CURR_TS),
    ('C1099', NULL, 5, 9, 2025, 250, 20, 270, 'VENMO', $CURR_TS );

-- Refresh the controller dynamic table to trigger the refresh of the other dynamic tables
ALTER DYNAMIC TABLE CONTROLLER REFRESH;

-- WAIT A FEW MINUTES FOR ALL THE DATA TO BE PROCESSED AND DATA QUALITY METRICS TO BE CALCULATED!!

-- In the meantime, let set contacts for our database.






-- *****************************************************************************************
-- Create Contacts for Data Governance and Quality Monitoring
-- *****************************************************************************************

USE ROLE governance_role;
-- Create a formal contact for data governance and quality monitoring
CREATE OR REPLACE CONTACT data_access_contact
  EMAIL_DISTRIBUTION_LIST = 'your-email@example.com'
  COMMENT = 'Who to contact for table access requests';
CREATE OR REPLACE CONTACT data_support_contact
  EMAIL_DISTRIBUTION_LIST = 'your-email@example.com'
  COMMENT = 'Who to contact for general support and pipeline issues';
CREATE OR REPLACE CONTACT data_steward_contact
  EMAIL_DISTRIBUTION_LIST = 'your-email@example.com'
  COMMENT = 'Who to contact for data quality monitoring and governance issues';

-- Set contacts for our database
ALTER DATABASE governance_db SET CONTACT ACCESS_APPROVAL = governance_db.sch.data_access_contact;
ALTER DATABASE governance_db SET CONTACT SUPPORT = governance_db.sch.data_support_contact;
ALTER DATABASE governance_db SET CONTACT STEWARD = governance_db.sch.data_steward_contact;







-- Let's view the DMF references for each table programmatically.
USE DATABASE governance_db;
USE SCHEMA INFORMATION_SCHEMA;
SELECT *
  FROM TABLE(
    INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
      REF_ENTITY_NAME => 'governance_db.sch.bronze_admin_only_customer',
      REF_ENTITY_DOMAIN => 'table'
    )
  );

SELECT *
  FROM TABLE(
    INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
      REF_ENTITY_NAME => 'governance_db.sch.bronze_admin_only_customer_orders',
      REF_ENTITY_DOMAIN => 'table'
    )
  );

  -- Could run for each of the tables



-- Review Data Quality Results

-- Open 'Catalog' » 'Database Explorer' » then select the object (eg. table, dynamic table, etc).
-- Select the 'Data Quality' tab, then 'Monitoring'.
-- https://docs.snowflake.com/user-guide/data-quality-ui-monitor#get-started



