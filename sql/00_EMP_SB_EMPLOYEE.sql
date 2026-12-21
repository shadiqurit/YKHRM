/* ============================================================================
   00_EMP_SB_EMPLOYEE.sql
   Table, constraints, indexes, sequence, and triggers to store ACTIVE employees
   selected for Service Benefit calculation before they are manually ended
   (HRM.EMP_ENDED) and marked inactive (HRM.PR_EMPLOYEE_LIST.EMP_STATUS = 'I').

   Rules enforced at the database level:
   - Only ACTIVE employees (HRM.PR_EMPLOYEE_LIST.EMP_STATUS = 'A' and NOT in
     HRM.EMP_ENDED) can be added to HRM.EMP_SB_EMPLOYEE.
   - An employee cannot have more than one non-cancelled entry.
   - LAST_WORKING_DAY cannot be earlier than EMP_JOINING_DATE.
   - Does NOT modify HRM.EMP_ENDED or HRM.PR_EMPLOYEE_LIST; ending and
     inactivating the employee remains a separate manual step after calculation.
   ============================================================================ */

CREATE TABLE HRM.EMP_SB_EMPLOYEE
(
    SB_EMP_ID          NUMBER (15)          NOT NULL,
    EMP_ID             NUMBER               NOT NULL,
    EMP_CODE           VARCHAR2 (50 BYTE)   NOT NULL,
    LAST_WORKING_DAY   DATE                 NOT NULL,
    ENDED_STATUS       CHAR (1 BYTE),
    STATUS             VARCHAR2 (20 BYTE)   DEFAULT 'PENDING' NOT NULL,
    REMARKS            VARCHAR2 (500 BYTE),
    CREATED_DATE       DATE                 DEFAULT SYSDATE NOT NULL,
    CREATED_BY         VARCHAR2 (200 BYTE),
    UPDATED_DATE       DATE,
    UPDATED_BY         VARCHAR2 (200 BYTE),
    ENDED_DATE         DATE,
    ENDED_BY           VARCHAR2 (200 BYTE),
    CONSTRAINT PK_EMP_SB_EMPLOYEE PRIMARY KEY (SB_EMP_ID),
    CONSTRAINT FK_EMP_SB_EMP_ID FOREIGN KEY (EMP_ID)
        REFERENCES HRM.PR_EMPLOYEE_LIST (EMP_ID),
    CONSTRAINT CK_EMP_SB_EMP_STATUS CHECK (
        STATUS IN ('PENDING', 'CALCULATED', 'ENDED', 'CANCELLED')
    )
);

-- Prevent duplicate active/processed entries for the same employee,
-- while allowing a new entry if a previous one was CANCELLED.
CREATE UNIQUE INDEX HRM.UQ_EMP_SB_EMP_ACTIVE
    ON HRM.EMP_SB_EMPLOYEE (CASE WHEN STATUS != 'CANCELLED' THEN EMP_ID END);

CREATE INDEX HRM.IDX_EMP_SB_EMP_ID
    ON HRM.EMP_SB_EMPLOYEE (EMP_ID);

CREATE INDEX HRM.IDX_EMP_SB_EMP_CODE
    ON HRM.EMP_SB_EMPLOYEE (EMP_CODE);

CREATE INDEX HRM.IDX_EMP_SB_EMP_LWD
    ON HRM.EMP_SB_EMPLOYEE (LAST_WORKING_DAY);

CREATE INDEX HRM.IDX_EMP_SB_EMP_STATUS
    ON HRM.EMP_SB_EMPLOYEE (STATUS);

CREATE SEQUENCE HRM.SEQ_EMP_SB_EMPLOYEE
    START WITH 1
    INCREMENT BY 1
    NOCACHE
    NOCYCLE;

CREATE OR REPLACE TRIGGER HRM.TRG_EMP_SB_EMPLOYEE_PK
    BEFORE INSERT
    ON HRM.EMP_SB_EMPLOYEE
    FOR EACH ROW
BEGIN
    IF :NEW.SB_EMP_ID IS NULL
    THEN
        SELECT HRM.SEQ_EMP_SB_EMPLOYEE.NEXTVAL
          INTO :NEW.SB_EMP_ID
          FROM DUAL;
    END IF;
END;
/

-- Enforce that only ACTIVE employees (EMP_STATUS = 'A' and not in EMP_ENDED)
-- can be added for Service Benefit, and maintain audit columns.
CREATE OR REPLACE TRIGGER HRM.TRG_EMP_SB_EMP_ACTIVE_ONLY
    BEFORE INSERT OR UPDATE
    ON HRM.EMP_SB_EMPLOYEE
    FOR EACH ROW
DECLARE
    v_emp_status     HRM.PR_EMPLOYEE_LIST.EMP_STATUS%TYPE;
    v_emp_code       HRM.PR_EMPLOYEE_LIST.EMP_CODE%TYPE;
    v_joining_date   HRM.PR_EMPLOYEE_LIST.EMP_JOINING_DATE%TYPE;
    v_ended_cnt      NUMBER := 0;
    v_user           VARCHAR2 (200);
BEGIN
    v_user := COALESCE (SYS_CONTEXT ('APEX$SESSION', 'APP_USER'), USER);

    IF INSERTING
    THEN
        IF :NEW.CREATED_DATE IS NULL
        THEN
            :NEW.CREATED_DATE := SYSDATE;
        END IF;

        IF :NEW.CREATED_BY IS NULL
        THEN
            :NEW.CREATED_BY := v_user;
        END IF;
    ELSIF UPDATING
    THEN
        :NEW.UPDATED_DATE := SYSDATE;
        :NEW.UPDATED_BY   := v_user;

        IF :NEW.STATUS = 'ENDED' AND :OLD.STATUS != 'ENDED'
        THEN
            :NEW.ENDED_DATE := NVL (:NEW.ENDED_DATE, SYSDATE);
            :NEW.ENDED_BY   := NVL (:NEW.ENDED_BY, v_user);
        END IF;
    END IF;

    -- Validate employee is ACTIVE when inserting, changing EMP_ID,
    -- or reactivating a previously CANCELLED row.
    IF INSERTING
       OR :NEW.EMP_ID != :OLD.EMP_ID
       OR (:OLD.STATUS = 'CANCELLED' AND :NEW.STATUS != 'CANCELLED')
    THEN
        BEGIN
            SELECT EMP_STATUS, EMP_CODE, EMP_JOINING_DATE
              INTO v_emp_status, v_emp_code, v_joining_date
              FROM HRM.PR_EMPLOYEE_LIST
             WHERE EMP_ID = :NEW.EMP_ID;
        EXCEPTION
            WHEN NO_DATA_FOUND
            THEN
                RAISE_APPLICATION_ERROR (
                    -20020,
                    'Employee not found in HRM.PR_EMPLOYEE_LIST.');
        END;

        IF NVL (v_emp_status, 'I') != 'A'
        THEN
            RAISE_APPLICATION_ERROR (
                -20021,
                'Only active employees (EMP_STATUS = ''A'') can be added for Service Benefit.');
        END IF;

        SELECT COUNT (1)
          INTO v_ended_cnt
          FROM HRM.EMP_ENDED
         WHERE EMP_ID = :NEW.EMP_ID;

        IF v_ended_cnt > 0
        THEN
            RAISE_APPLICATION_ERROR (
                -20022,
                'Employee is already in HRM.EMP_ENDED. Only active employees can be added for Service Benefit.');
        END IF;

        IF :NEW.EMP_CODE IS NULL
        THEN
            :NEW.EMP_CODE := v_emp_code;
        END IF;

        IF v_joining_date IS NOT NULL
           AND TRUNC (:NEW.LAST_WORKING_DAY) < TRUNC (v_joining_date)
        THEN
            RAISE_APPLICATION_ERROR (
                -20023,
                'LAST_WORKING_DAY cannot be earlier than the employee joining date.');
        END IF;
    ELSIF UPDATING AND :NEW.LAST_WORKING_DAY != :OLD.LAST_WORKING_DAY
    THEN
        SELECT EMP_JOINING_DATE
          INTO v_joining_date
          FROM HRM.PR_EMPLOYEE_LIST
         WHERE EMP_ID = :NEW.EMP_ID;

        IF v_joining_date IS NOT NULL
           AND TRUNC (:NEW.LAST_WORKING_DAY) < TRUNC (v_joining_date)
        THEN
            RAISE_APPLICATION_ERROR (
                -20023,
                'LAST_WORKING_DAY cannot be earlier than the employee joining date.');
        END IF;
    END IF;
END;
/
