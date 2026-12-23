/* ============================================================================
   01_EMP_SERVICE_BENEFIT.sql
   Table, constraints, indexes, sequence, and triggers for Service Benefit
   processing:
   - RECORD_TYPE = 'TEMP'  : Temporary / test calculation for active employees
                             (can be deleted/re-run).
   - RECORD_TYPE = 'FINAL' : Final submitted benefit ONLY for active employees
                             registered in HRM.EMP_SB_EMPLOYEE (locked against
                             delete and calculation edits by DB trigger).
   - Already-inactive / ended employees are kept completely separate and do not
     get records in this table.
   ============================================================================ */

CREATE TABLE HRM.EMP_SERVICE_BENEFIT
(
    SB_ID               NUMBER (15)          NOT NULL,
    SB_EMP_ID           NUMBER (15),
    EMP_ID              NUMBER               NOT NULL,
    EMP_CODE            VARCHAR2 (50 BYTE)   NOT NULL,
    END_NO              NUMBER (15),
    DPT_ID              NUMBER,
    DSG_ID              NUMBER,
    EMP_NAME            VARCHAR2 (200 BYTE),
    DESIG_NAME          VARCHAR2 (200 BYTE),
    SEC_NAME            VARCHAR2 (200 BYTE),
    ENDED_STATUS        CHAR (1 BYTE),
    JOINING_DATE        DATE                 NOT NULL,
    LAST_WORKING_DAY    DATE                 NOT NULL,
    SERVICE_MONTHS      NUMBER (5)           DEFAULT 0 NOT NULL,
    SERVICE_YEARS       NUMBER (5)           NOT NULL,
    AGROSS              NUMBER (16, 2)       NOT NULL,
    ABASIC              NUMBER (16, 2)       NOT NULL,
    DAILY_WAGES_RATE    NUMBER (16, 2)       NOT NULL,
    ENTITLED_DAYS       NUMBER (5)           NOT NULL,
    TOTAL_BENEFIT       NUMBER (16, 2)       NOT NULL,
    STAMP_AMT           NUMBER (10, 2)       DEFAULT 10 NOT NULL,
    PAYABLE_AMT         NUMBER (16, 2)       NOT NULL,
    OPT2_TOTAL_BENEFIT  NUMBER (16, 2)       DEFAULT 0 NOT NULL,
    OPT2_STAMP_AMT      NUMBER (10, 2)       DEFAULT 10 NOT NULL,
    OPT2_PAYABLE_AMT    NUMBER (16, 2)       DEFAULT 0 NOT NULL,
    NOTICE_PAY_MONTHS   NUMBER (5)           DEFAULT 2 NOT NULL,
    NOTICE_TOTAL_SALARY NUMBER (16, 2)       DEFAULT 0 NOT NULL,
    NOTICE_STAMP_AMT    NUMBER (10, 2)       DEFAULT 10 NOT NULL,
    NOTICE_NET_PAY      NUMBER (16, 2)       DEFAULT 0 NOT NULL,
    RECORD_TYPE         VARCHAR2 (10 BYTE)   DEFAULT 'TEMP' NOT NULL,
    BENEFIT_STATUS      VARCHAR2 (20 BYTE)   DEFAULT 'TEMP' NOT NULL,
    PROCESS_DATE        DATE                 DEFAULT SYSDATE NOT NULL,
    PROCESSED_BY        VARCHAR2 (200 BYTE),
    FINALIZED_DATE      DATE,
    FINALIZED_BY        VARCHAR2 (200 BYTE),
    PAID_DATE           DATE,
    PAID_BY             VARCHAR2 (200 BYTE),
    REMARKS             VARCHAR2 (500 BYTE),
    CONSTRAINT PK_EMP_SERVICE_BENEFIT PRIMARY KEY (SB_ID),
    CONSTRAINT FK_EMP_SB_QUEUE FOREIGN KEY (SB_EMP_ID)
        REFERENCES HRM.EMP_SB_EMPLOYEE (SB_EMP_ID),
    CONSTRAINT CK_EMP_SB_REC_TYPE CHECK (RECORD_TYPE IN ('TEMP', 'FINAL')),
    CONSTRAINT CK_EMP_SB_STATUS CHECK (BENEFIT_STATUS IN ('TEMP', 'FINAL', 'PAID')),
    CONSTRAINT CK_EMP_SB_MONTHS CHECK (SERVICE_MONTHS >= 0),
    CONSTRAINT CK_EMP_SB_YEARS CHECK (SERVICE_YEARS >= 0),
    CONSTRAINT CK_EMP_SB_PAYABLE CHECK (PAYABLE_AMT >= 0),
    CONSTRAINT CK_EMP_SB_OPT2_PAYABLE CHECK (OPT2_PAYABLE_AMT >= 0),
    CONSTRAINT CK_EMP_SB_NOTICE_MONTHS CHECK (NOTICE_PAY_MONTHS >= 0),
    CONSTRAINT CK_EMP_SB_NOTICE_NET CHECK (NOTICE_NET_PAY >= 0)
);

-- Only ONE FINAL record is allowed per employee (prevents double payment),
-- while allowing TEMP test calculations freely.
CREATE UNIQUE INDEX HRM.UQ_EMP_SB_FINAL_EMP
    ON HRM.EMP_SERVICE_BENEFIT (CASE WHEN RECORD_TYPE = 'FINAL' THEN EMP_ID END);

CREATE INDEX HRM.IDX_EMP_SB_EMP
    ON HRM.EMP_SERVICE_BENEFIT (EMP_ID);

CREATE INDEX HRM.IDX_EMP_SB_QUEUE
    ON HRM.EMP_SERVICE_BENEFIT (SB_EMP_ID);

CREATE INDEX HRM.IDX_EMP_SB_DPT
    ON HRM.EMP_SERVICE_BENEFIT (DPT_ID);

CREATE INDEX HRM.IDX_EMP_SB_LWD
    ON HRM.EMP_SERVICE_BENEFIT (LAST_WORKING_DAY);

CREATE INDEX HRM.IDX_EMP_SB_TYPE_STATUS
    ON HRM.EMP_SERVICE_BENEFIT (RECORD_TYPE, BENEFIT_STATUS);

CREATE INDEX HRM.IDX_EMP_SB_CODE
    ON HRM.EMP_SERVICE_BENEFIT (EMP_CODE);

CREATE SEQUENCE HRM.SEQ_EMP_SERVICE_BENEFIT
    START WITH 1
    INCREMENT BY 1
    NOCACHE
    NOCYCLE;

CREATE OR REPLACE TRIGGER HRM.TRG_EMP_SERVICE_BENEFIT_PK
    BEFORE INSERT
    ON HRM.EMP_SERVICE_BENEFIT
    FOR EACH ROW
BEGIN
    IF :NEW.SB_ID IS NULL
    THEN
        SELECT HRM.SEQ_EMP_SERVICE_BENEFIT.NEXTVAL
          INTO :NEW.SB_ID
          FROM DUAL;
    END IF;
END;
/

-- Database-level protection: once FINAL submitted, a record can NEVER be
-- deleted and its calculation/identity columns can NEVER be altered.
CREATE OR REPLACE TRIGGER HRM.TRG_EMP_SB_PROTECT_FINAL
    BEFORE DELETE OR UPDATE
    ON HRM.EMP_SERVICE_BENEFIT
    FOR EACH ROW
BEGIN
    IF DELETING
    THEN
        IF :OLD.RECORD_TYPE = 'FINAL'
        THEN
            RAISE_APPLICATION_ERROR (
                -20010,
                'Final submitted service benefit records cannot be deleted.');
        END IF;
    ELSIF UPDATING
    THEN
        IF :OLD.RECORD_TYPE = 'FINAL'
        THEN
            IF    :NEW.RECORD_TYPE != 'FINAL'
               OR :NEW.EMP_ID != :OLD.EMP_ID
               OR :NEW.JOINING_DATE != :OLD.JOINING_DATE
               OR :NEW.LAST_WORKING_DAY != :OLD.LAST_WORKING_DAY
               OR :NEW.SERVICE_MONTHS != :OLD.SERVICE_MONTHS
               OR :NEW.SERVICE_YEARS != :OLD.SERVICE_YEARS
               OR :NEW.AGROSS != :OLD.AGROSS
               OR :NEW.ABASIC != :OLD.ABASIC
               OR :NEW.ENTITLED_DAYS != :OLD.ENTITLED_DAYS
               OR :NEW.TOTAL_BENEFIT != :OLD.TOTAL_BENEFIT
               OR :NEW.STAMP_AMT != :OLD.STAMP_AMT
               OR :NEW.PAYABLE_AMT != :OLD.PAYABLE_AMT
               OR :NEW.OPT2_TOTAL_BENEFIT != :OLD.OPT2_TOTAL_BENEFIT
               OR :NEW.OPT2_STAMP_AMT != :OLD.OPT2_STAMP_AMT
               OR :NEW.OPT2_PAYABLE_AMT != :OLD.OPT2_PAYABLE_AMT
               OR :NEW.NOTICE_PAY_MONTHS != :OLD.NOTICE_PAY_MONTHS
               OR :NEW.NOTICE_TOTAL_SALARY != :OLD.NOTICE_TOTAL_SALARY
               OR :NEW.NOTICE_STAMP_AMT != :OLD.NOTICE_STAMP_AMT
               OR :NEW.NOTICE_NET_PAY != :OLD.NOTICE_NET_PAY
            THEN
                RAISE_APPLICATION_ERROR (
                    -20011,
                    'Final submitted service benefit amounts and details are locked and cannot be modified.');
            END IF;
        END IF;
    END IF;
END;
/
