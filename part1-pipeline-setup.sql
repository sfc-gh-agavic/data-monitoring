
USE ROLE ACCOUNTADMIN;
CREATE WAREHOUSE IF NOT EXISTS governance_wh;
CREATE ROLE IF NOT EXISTS governance_role;
CREATE ROLE IF NOT EXISTS analyst_role;
GRANT CREATE DATABASE ON ACCOUNT TO ROLE governance_role;
GRANT USAGE, OPERATE ON WAREHOUSE governance_wh TO ROLE governance_role;
GRANT USAGE, OPERATE ON WAREHOUSE governance_wh TO ROLE analyst_role;
GRANT ROLE governance_role TO USER john;
GRANT ROLE analyst_role TO USER john;

--
USE ROLE governance_role;
CREATE DATABASE IF NOT EXISTS governance_db;
CREATE SCHEMA IF NOT EXISTS sch;
GRANT USAGE ON DATABASE governance_db TO ROLE analyst_role;
GRANT USAGE ON SCHEMA governance_db.sch TO ROLE analyst_role;

-- ============================================================
-- PART 1: DATA ENGINEER TASK: Build a pipeline!
-- ============================================================


-- **** Bronze Layer (ingestion)  ****

use schema governance_db.sch;

-- Create a stage for clickstream data files
CREATE OR REPLACE STAGE ext_aws_s3_stage
  STORAGE_INTEGRATION = ext_aws_s3
  URL = 's3://mybucket/csv/'
;

-- List the files in the stage
ls @ext_aws_s3_stage;

-- Create an external table for the clickstream data

CREATE OR REPLACE EXTERNAL TABLE BRONZE_ADMIN_ONLY_CLICKSTREAM_DATA (
    ORDER_ID INTEGER AS (VALUE:c1::INTEGER),
    CUSTOMER_ID VARCHAR AS (VALUE:c2::VARCHAR),
    SESSION_ID VARCHAR AS (VALUE:c3::VARCHAR),
    PLATFORM VARCHAR AS (VALUE:c4::VARCHAR),
    USER_AGENT VARCHAR AS (VALUE:c5::VARCHAR),
    IP_ADDRESS VARCHAR AS (VALUE:c6::VARCHAR),
    EVENT_TIMESTAMP TIMESTAMP AS (VALUE:c7::TIMESTAMP),
    CURRENT_PAGE VARCHAR AS (VALUE:c8::VARCHAR),
    REFERRER_PAGE VARCHAR AS (VALUE:c9::VARCHAR),
    DEVICE_TYPE VARCHAR AS (VALUE:c10::VARCHAR),
    BROWSER VARCHAR AS (VALUE:c11::VARCHAR),
    OPERATING_SYSTEM VARCHAR AS (VALUE:c12::VARCHAR),
    SCREEN_RESOLUTION VARCHAR AS (VALUE:c13::VARCHAR),
    EVENT_TYPE VARCHAR AS (VALUE:c14::VARCHAR)
)
LOCATION = @ext_aws_s3_stage/
FILE_FORMAT = (TYPE = 'CSV' FIELD_DELIMITER = ',' SKIP_HEADER = 1);

CREATE OR REPLACE TABLE BRONZE_ADMIN_ONLY_CUSTOMER (
    CUSTOMER_ID VARCHAR,                       
    FIRST_NAME VARCHAR,             
    LAST_NAME VARCHAR,              
    STREET_ADDRESS VARCHAR,         
    STATE VARCHAR,                  
    CITY VARCHAR,                   
    ZIP VARCHAR,                    
    PHONE_NUMBER VARCHAR,           
    EMAIL VARCHAR,                  
    SSN VARCHAR,                    
    BIRTHDATE VARCHAR,              
    JOB VARCHAR,                    
    CREDITCARD VARCHAR,             
    COMPANY VARCHAR,                
    OPTIN VARCHAR, 
    LOAD_TS_UTC TIMESTAMP_NTZ(9) DEFAULT SYSDATE()
);

-- Customer Orders in Bronze
CREATE OR REPLACE TABLE BRONZE_ADMIN_ONLY_CUSTOMER_ORDERS (
    CUSTOMER_ID VARCHAR,            
    ORDER_ID INTEGER,               
    ORDER_DAY INT,                 
    ORDER_MONTH INT,               
    ORDER_YEAR INT,                
    ORDER_AMOUNT NUMBER(10,2),             
    ORDER_TAX NUMBER(10,2),                
    ORDER_TOTAL NUMBER(10,2),              
    PAYMENT_TYPE VARCHAR,             -- e.g., 'CREDIT_CARD', 'PAYPAL', 'BANK_TRANSFER'
    LOAD_TS_UTC TIMESTAMP_NTZ(9) DEFAULT SYSDATE()
);

-- **** Silver Layer (Cleaned and Governed Only) ****

CREATE OR REPLACE VIEW SILVER_GOVERNED_CLICKSTREAM_DATA
AS
SELECT 
    ORDER_ID,
    CUSTOMER_ID,
    SESSION_ID,
    PLATFORM,
    USER_AGENT,
    IP_ADDRESS,
    EVENT_TIMESTAMP,
    CURRENT_PAGE,
    REFERRER_PAGE,
    DEVICE_TYPE,
    BROWSER,
    OPERATING_SYSTEM,
    SCREEN_RESOLUTION,
    EVENT_TYPE
FROM BRONZE_ADMIN_ONLY_CLICKSTREAM_DATA;


CREATE OR REPLACE DYNAMIC TABLE SILVER_GOVERNED_CUSTOMER
TARGET_LAG = DOWNSTREAM
WAREHOUSE = governance_wh
AS
SELECT 
    CUSTOMER_ID,
    FIRST_NAME,
    LAST_NAME,
    STREET_ADDRESS,
    STATE,
    CITY,
    ZIP,
    PHONE_NUMBER,
    EMAIL,
    SSN,
    BIRTHDATE,
    JOB,
    CREDITCARD,
    COMPANY,
    OPTIN
FROM BRONZE_ADMIN_ONLY_CUSTOMER;


CREATE OR REPLACE DYNAMIC TABLE SILVER_GOVERNED_CUSTOMER_ORDERS 
TARGET_LAG = DOWNSTREAM
WAREHOUSE = governance_wh
AS
SELECT
    CUSTOMER_ID,
    ORDER_ID,
    TRY_TO_DATE(ORDER_YEAR || '-' || ORDER_MONTH || '-' || ORDER_DAY, 'YYYY-MM-DD') AS ORDER_TS,
    ORDER_AMOUNT,
    ORDER_TAX,  
    ORDER_TOTAL,  
    PAYMENT_TYPE
FROM BRONZE_ADMIN_ONLY_CUSTOMER_ORDERS;



-- ** Gold Layer (Aggregated by Platform) **
CREATE OR REPLACE VIEW GOLD_USER_ORDER_PLATFORM_SUMMARY AS
SELECT 
    c.platform,
    COUNT(DISTINCT c.order_id) as total_orders,
    COUNT(DISTINCT c.customer_id) as unique_customers,
    AVG(o.order_total) as avg_order_value,
    SUM(o.order_total) as total_revenue
FROM SILVER_GOVERNED_CLICKSTREAM_DATA c
JOIN SILVER_GOVERNED_CUSTOMER_ORDERS o ON c.order_id = o.order_id
WHERE c.event_type = 'order_complete'
GROUP BY c.platform
;


-- **** Gold Layer (Aggregated by Customer State and Payment Type) ****

CREATE OR REPLACE DYNAMIC TABLE GOLD_USER_SALES_SUMMARY 
TARGET_LAG = DOWNSTREAM
WAREHOUSE = governance_wh
AS
SELECT
    c.STATE,
    o.PAYMENT_TYPE,
    COUNT(DISTINCT o.ORDER_ID) AS TOTAL_ORDERS,
    SUM(o.ORDER_AMOUNT) AS TOTAL_AMOUNT,
    SUM(o.ORDER_TAX) AS TOTAL_TAX,
    SUM(o.ORDER_TOTAL) AS TOTAL_REVENUE
FROM SILVER_GOVERNED_CUSTOMER_ORDERS o
JOIN SILVER_GOVERNED_CUSTOMER c
    ON c.CUSTOMER_ID = o.CUSTOMER_ID
WHERE o.ORDER_AMOUNT IS NOT NULL
GROUP BY c.STATE, o.PAYMENT_TYPE;


-- **** Controller Dynamic Table ****

-- A useful pattern is to use a controller dynamic table to drive the refresh of the other dynamic tables.
-- https://docs.snowflake.com/en/user-guide/dynamic-tables-create#use-a-controller-dynamic-table-for-complex-task-graphs
CREATE OR REPLACE DYNAMIC TABLE CONTROLLER
TARGET_LAG = '10 minute'
WAREHOUSE = governance_wh
INITIALIZE = on_create  
AS
SELECT 1 A FROM GOLD_USER_SALES_SUMMARY LIMIT 0;


