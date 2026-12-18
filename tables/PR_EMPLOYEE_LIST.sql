CREATE TABLE HRM.PR_EMPLOYEE_LIST
(
    EMP_ID                NUMBER,
    EMP_TITLE             VARCHAR2 (10 BYTE),
    EMP_F_NAME            VARCHAR2 (100 BYTE),
    EMP_M_NAME            VARCHAR2 (100 BYTE),
    EMP_L_NAME            VARCHAR2 (100 BYTE),
    EMP_NICK_NAME         VARCHAR2 (100 BYTE),
    EMP_CODE_NAME         VARCHAR2 (10 BYTE),
    EMP_FATHER_NNAME      VARCHAR2 (100 BYTE),
    EMP_MOTHER_NAME       VARCHAR2 (100 BYTE),
    EMP_SPOUSE_NAME       VARCHAR2 (100 BYTE),
    NUMBER_OF_CHILDREN    NUMBER,
    EMP_PHONE             VARCHAR2 (30 BYTE),
    EMP_CELL              VARCHAR2 (30 BYTE),
    EMP_EMAIL             VARCHAR2 (50 BYTE),
    EMP_URL               VARCHAR2 (100 BYTE),
    EMP_GENDER            VARCHAR2 (1 BYTE),
    EMP_MARITAL_STATUS    VARCHAR2 (1 BYTE),
    EMP_DATE_OF_BIRTH     DATE,
    EMP_PLACE_OF_BIRTH    VARCHAR2 (100 BYTE),
    EMP_NATIONALITY       VARCHAR2 (100 BYTE),
    EMP_TIN_NO            VARCHAR2 (50 BYTE),
    EMP_BLOOD_GROUP       VARCHAR2 (10 BYTE),
    EMP_CODE              VARCHAR2 (50 BYTE) NOT NULL,
    EMP_BARCODE           VARCHAR2 (100 BYTE),
    EMP_LOCAL_FOREIGN     VARCHAR2 (1 BYTE),
    DSG_ID                NUMBER,
    DPT_ID                NUMBER,
    EMP_TYPE_ID           NUMBER,
    EMP_JOINING_DATE      DATE,
    EMP_STATUS            CHAR (1 BYTE),
    EMP_RETIRE_DATE       DATE,
    MEDICAL_CLEARANCE     VARCHAR2 (1 BYTE),
    POLICE_CLEARANCE      VARCHAR2 (1 BYTE),
    DISABELITIES          VARCHAR2 (100 BYTE),
    EMP_NOTE              VARCHAR2 (1000 BYTE),
    APP_USER_ID           NUMBER,
    SYS_ENTRY_DATE        DATE,
    PROJECT_ID            NUMBER,
    EMP_GRADE_ID          NUMBER,
    EMP_LANGUAGE          VARCHAR2 (100 BYTE),
    APPRAISAL_DATE        DATE,
    ENTERED_BY            VARCHAR2 (200 BYTE),
    LEAVE_COUNT           NUMBER (8),
    PAYMENT_MODE          VARCHAR2 (100 BYTE),
    RELIGION              VARCHAR2 (100 BYTE),
    SHIFT                 VARCHAR2 (50 BYTE),
    GROSS_SALARY          NUMBER (20, 2),
    BASIC_SALARY          NUMBER (20, 2),
    ID_PRINT              VARCHAR2 (1 BYTE),
    OTASIGN               VARCHAR2 (1 BYTE),
    TFN                   NUMBER (12, 2),
    NBILL                 NUMBER (12, 2),
    LOCATION              VARCHAR2 (30 BYTE),
    HAMT                  NUMBER (10, 2),
    JOB_TYPE              VARCHAR2 (1 BYTE),
    COMP_ID               NUMBER (2),
    ATTEN_BUNS            NUMBER (8),
    BONUS_PER             NUMBER (4),
    SEC_ID                NUMBER (10),
    AGROSS                NUMBER (16, 2),
    ABASIC                NUMBER (16, 2),
    IDATE                 DATE,
    WDAY                  VARCHAR2 (50 BYTE),
    NEXT_OT               VARCHAR2 (1 BYTE),
    B_OT                  VARCHAR2 (1 BYTE),
    TWORK                 VARCHAR2 (70 BYTE),
    EMP_TYPE              VARCHAR2 (70 BYTE),
    GROSSNEW              NUMBER (18, 2),
    GROSSNEWB             NUMBER (18, 2),
    BASICNEW              NUMBER (18, 2),
    BASICNEWB             NUMBER (18, 2),
    SUPER_ID              VARCHAR2 (10 BYTE),
    PER_ADD               VARCHAR2 (300 BYTE),
    ADDRESS               VARCHAR2 (200 BYTE),
    VILL                  VARCHAR2 (200 BYTE),
    POSTO                 VARCHAR2 (100 BYTE),
    THANA                 VARCHAR2 (100 BYTE),
    DIST                  VARCHAR2 (100 BYTE),
    IMAGE                 BLOB,
    FILE_NAME             VARCHAR2 (100 BYTE),
    MIMETYPE              VARCHAR2 (100 BYTE),
    UPD_DATE              DATE,
    EMP_NID               VARCHAR2 (30 BYTE),
    EMRG_CONTACT          VARCHAR2 (30 BYTE),
    ID_ISSUE              DATE,
    AHR                   NUMBER,
    BHR                   NUMBER,
    ORIGINAL_FILE_NAME    VARCHAR2 (100 BYTE)
);


ALTER TABLE HRM.PR_EMPLOYEE_LIST
    ADD (CONSTRAINT PR_EMPLOYEE_LIST_PK PRIMARY KEY (EMP_ID),
         CONSTRAINT PR_EMPLOYEE_LIST_U01 UNIQUE (EMP_CODE));


CREATE INDEX HRM.PR_EMPLOYEE_LIST_CELL_IDX
    ON HRM.PR_EMPLOYEE_LIST (EMP_CELL);

CREATE INDEX HRM.PR_EMPLOYEE_LIST_DPT_IDX
    ON HRM.PR_EMPLOYEE_LIST (DPT_ID);

CREATE INDEX HRM.PR_EMPLOYEE_LIST_DSG_IDX
    ON HRM.PR_EMPLOYEE_LIST (DSG_ID);

CREATE INDEX HRM.PR_EMPLOYEE_LIST_JOIN_IDX
    ON HRM.PR_EMPLOYEE_LIST (EMP_JOINING_DATE);

CREATE INDEX HRM.PR_EMPLOYEE_LIST_PROJECT_IDX
    ON HRM.PR_EMPLOYEE_LIST (PROJECT_ID);

CREATE INDEX HRM.PR_EMPLOYEE_LIST_STATUS_IDX
    ON HRM.PR_EMPLOYEE_LIST (EMP_STATUS);

CREATE OR REPLACE TRIGGER HRM.PR_EMPLOYEE_LIST_EMP_ID_TRG
    BEFORE INSERT
    ON hrm.PR_EMPLOYEE_LIST
    FOR EACH ROW
BEGIN
    SELECT NVL (MAX (TO_NUMBER (EMP_ID)), 0) + 1
      INTO :new.EMP_ID
      FROM hrm.PR_EMPLOYEE_LIST;
END;
/


CREATE OR REPLACE TRIGGER HRM.TRG_SYNC_EMP_SALARY
    AFTER INSERT
    ON HRM.PR_EMPLOYEE_LIST
    FOR EACH ROW
    -- Only fire if AGROSS is not null
    WHEN (NEW.agross IS NOT NULL)
DECLARE
    v_count   NUMBER;
BEGIN
    -- Check if the employee already exists in the salary master
    SELECT COUNT (*)
      INTO v_count
      FROM EMP_SALARY_MASTER
     WHERE EMP_ID = :NEW.emp_id;

    -- Only insert if the count is 0
    IF v_count = 0
    THEN
        INSERT INTO EMP_SALARY_MASTER (EMP_SALARY_ID,
                                       EMP_ID,
                                       AGROSS,
                                       ABASIC,
                                       AHR,
                                       BGROSS,
                                       BBASIC,
                                       BHR)
                 VALUES (
                            (SELECT COALESCE (MAX (EMP_SALARY_ID), 0) + 1
                               FROM EMP_SALARY_MASTER),
                            :NEW.emp_id,
                            :NEW.agross,
                            :NEW.abasic,
                            ROUND ((:NEW.agross - 2450) / 3),
                            :NEW.gross_salary,
                            :NEW.basic_salary,
                            ROUND ((:NEW.gross_salary - 2450) / 3));
    END IF;
END;
/


GRANT SELECT ON HRM.PR_EMPLOYEE_LIST TO LINK05;