
-- *****************************************************************************************
-- PART 4: Add AI_CLASSIFY FUNCTION TO DETERMINE IS_GOVERNMENT_IND AND IS_STUDENT_IND
-- *****************************************************************************************

-- Create a view on top of the Silver Customer table
CREATE OR REPLACE VIEW SILVER_GOVERNED_CUSTOMER_VIEW AS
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
    OPTIN, 
    -- ADD AI_CLASSIFY FUNCTION TO DETERMINE IS_GOVERNMENT_IND 
    AI_CLASSIFY(
        CONCAT('Email: ', NVL(EMAIL, 'UNKNOWN'), ' Company: ', NVL(COMPANY, 'UNKNOWN')), 
        ['IS GOVERNMENT', 'NOT GOVERNMENT'],
        {
            'task_description': 'Classify if the customer is associated with a government organization based on their email domain and company name',
            'output_mode': 'single'
        }
    ):labels[0] AS IS_GOVERNMENT_IND,
    -- ADD AI_CLASSIFY FUNCTION TO DETERMINE IS_STUDENT_IND
    AI_CLASSIFY(
        CONCAT('Email: ', NVL(EMAIL, 'UNKNOWN'), ' Company: ', NVL(COMPANY, 'UNKNOWN')), 
        ['IS STUDENT', 'NOT STUDENT'],
        {
            'task_description': 'Classify if the customer is a student based on their email domain and company name',
            'output_mode': 'single'
        }
    ):labels[0] AS IS_STUDENT_IND
FROM SILVER_GOVERNED_CUSTOMER;

SELECT CUSTOMER_ID, EMAIL, COMPANY, IS_GOVERNMENT_IND, IS_STUDENT_IND FROM SILVER_GOVERNED_CUSTOMER_VIEW;

SET CURR_TS = SYSDATE();
INSERT INTO GOVERNANCE_DB.SCH.BRONZE_ADMIN_ONLY_CUSTOMER VALUES
    ('C1005', 'Robert', 'Johnson', '1400 Independence Ave SW', 'DC', 'Washington', '20250', '202-461-9700', 'robert.johnson@va.gov', '333-44-5555', '1982-03-15', 'Program Analyst', '4242424242424242', 'Veterans Affairs', 'Y', $CURR_TS),
    ('C1006', 'Sarah', 'Williams', '500 Lincoln Dr', 'WI', 'Madison', '53706', '608-262-1234', 'sarah.williams@wisc.edu', '444-55-6666', '2001-09-22', 'Student', '5555555555554444', 'UW - Madison', 'N', $CURR_TS);

INSERT INTO GOVERNANCE_DB.SCH.BRONZE_ADMIN_ONLY_CUSTOMER_ORDERS VALUES
    ('C1005', 7, 6, 9, 2025, 175, 14, 189, 'CREDIT_CARD', $CURR_TS),
    ('C1006', 8, 7, 9, 2025, 85, 6.80, 91.80, 'PAYPAL', $CURR_TS);



SELECT CUSTOMER_ID, EMAIL, COMPANY, IS_GOVERNMENT_IND, IS_STUDENT_IND FROM SILVER_GOVERNED_CUSTOMER_VIEW;