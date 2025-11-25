
-- =========================================================================
-- PART 5: DATA GOVERNANCE TASK: Classify, tag, and monitor sensitive data!
-- DOCS: https://docs.snowflake.com/user-guide/classify-auto
-- =========================================================================

-- Setup
USE ROLE ACCOUNTADMIN;
USE SCHEMA governance_db.sch;
GRANT EXECUTE AUTO CLASSIFICATION ON DATABASE governance_db TO ROLE governance_role;
GRANT DATABASE ROLE SNOWFLAKE.CLASSIFICATION_ADMIN TO ROLE governance_role;
GRANT CREATE SNOWFLAKE.DATA_PRIVACY.CLASSIFICATION_PROFILE ON SCHEMA governance_db.sch TO ROLE governance_role;
GRANT APPLY TAG ON ACCOUNT TO ROLE governance_role;


-- Classification Profile
USE ROLE governance_role;
USE schema governance_db.sch;


-- Decide how you want to track the presence of sensitive data and how you want to protect it.

-- Create a custom tag to track the presence of sensitive data
CREATE OR REPLACE TAG pii PROPAGATE = ON_DEPENDENCY_AND_DATA_MOVEMENT;

-- Create a policy to protect data and control who has access to sensitive data.
CREATE OR REPLACE MASKING POLICY pii_mask AS (val STRING) RETURNS STRING ->
  CASE
    WHEN CURRENT_ROLE() IN ('GOVERNANCE_ROLE') THEN VAL
    WHEN SYSTEM$GET_TAG_ON_CURRENT_COLUMN('governance_db.sch.pii') = 'true' THEN 
        CASE
            WHEN CURRENT_ROLE() IN ('ANALYST_ROLE') THEN '*REDACTED*'
            ELSE '*********'
        END
    ELSE VAL
  END;


-- Associate the policy with the tag.
ALTER TAG pii SET MASKING POLICY pii_mask;

-- Create the classification profile to specify what qualifies a table to be classified and 
-- what classifiers and custom tags to use on the table

CREATE OR REPLACE SNOWFLAKE.DATA_PRIVACY.CLASSIFICATION_PROFILE
  sensitive_data_detection_profile(
    {
      'minimum_object_age_for_classification_days': 0,
      'maximum_classification_validity_days': 30,
      'auto_tag': true,
      'classify_views': true, 
      'tag_map': {
          'column_tag_map': [
              {
                  'semantic_categories': ['NAME', 'EMAIL', 'TAX_IDENTIFIER', 'PHONE_NUMBER', 'STREET_ADDRESS','PAYMENT_CARD'],
                  'tag_name': 'governance_db.sch.pii',
                  'tag_value': 'true'
              }
          ]
      } 
    });


-- Create custom classifiers to define your own categories as part of classification process
CREATE OR REPLACE SNOWFLAKE.DATA_PRIVACY.CUSTOM_CLASSIFIER governance_classifiers();

-- Create a classifier for the CUSTOMER_ID column to identify customer identifiers.
CALL governance_classifiers!ADD_REGEX(
    'CUSTOMER_ID',
    'IDENTIFIER',
    '^C[0-9]{4}$',
    '.*CUSTOMER.*',
    'Classifier for customer Identifier'
);

-- Add the custom classifiers to the classification profile
CALL sensitive_data_detection_profile!SET_CUSTOM_CLASSIFIERS({ 'governance_classifiers': governance_classifiers!LIST() });

SELECT sensitive_data_detection_profile!DESCRIBE();

-- Apply profile, start the background process of monitoring tables in the schema
-- This automatically classifies them for sensitive data.
ALTER DATABASE governance_db
 SET CLASSIFICATION_PROFILE = 'governance_db.sch.sensitive_data_detection_profile';


SHOW SNOWFLAKE.DATA_PRIVACY.CLASSIFICATION_PROFILE;
SELECT SYSTEM$SHOW_SENSITIVE_DATA_MONITORED_ENTITIES();



-- WAIT UP TO **1 HOUR**
CALL SYSTEM$GET_CLASSIFICATION_RESULT('GOVERNANCE_DB.SCH.BRONZE_ADMIN_ONLY_CUSTOMER');
CALL SYSTEM$GET_CLASSIFICATION_RESULT('GOVERNANCE_DB.SCH.BRONZE_ADMIN_ONLY_CUSTOMER_ORDERS');
 

