/* ============================================================================
   05_MIGRATE_NOTICE_PAY.sql
   Safe upgrade script for an EXISTING database where HRM.EMP_SERVICE_BENEFIT
   was already created (with Option 1 & Option 2).
   - Adds NOTICE_PAY_MONTHS (default 2), NOTICE_TOTAL_SALARY,
     NOTICE_STAMP_AMT, NOTICE_NET_PAY
   - Relaxes CK_EMP_SB_MONTHS from >= 3 to >= 0 so active employees with
     < 3 months service can receive Notice Pay (Page 103), while Service
     Benefit Option 1 (Page 101) & Option 2 (Page 102) remain >= 3 months
   - Backfills Notice Pay amounts on existing rows (2 months basic; stamp 10
     if total > 10 else 0; net pay = total - stamp)
   - Updates protection trigger HRM.TRG_EMP_SB_PROTECT_FINAL to lock
     Option 1, Option 2, and Notice Pay columns on FINAL records

   After running this script, re-run:
     1) sql/02_V_EMP_SERVICE_BENEFIT.sql
     2) sql/03_PKG_SERVICE_BENEFIT.sql
   ============================================================================ */

-- 1. Add Notice Pay columns if not already present
DECLARE
    v_cnt   NUMBER;
BEGIN
    SELECT COUNT (1) INTO v_cnt
      FROM ALL_TAB_COLUMNS
     WHERE OWNER = 'HRM' AND TABLE_NAME = 'EMP_SERVICE_BENEFIT' AND COLUMN_NAME = 'NOTICE_PAY_MONTHS';
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'ALTER TABLE HRM.EMP_SERVICE_BENEFIT ADD (NOTICE_PAY_MONTHS NUMBER(5) DEFAULT 2 NOT NULL)';
    END IF;

    SELECT COUNT (1) INTO v_cnt
      FROM ALL_TAB_COLUMNS
     WHERE OWNER = 'HRM' AND TABLE_NAME = 'EMP_SERVICE_BENEFIT' AND COLUMN_NAME = 'NOTICE_TOTAL_SALARY';
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'ALTER TABLE HRM.EMP_SERVICE_BENEFIT ADD (NOTICE_TOTAL_SALARY NUMBER(16,2) DEFAULT 0 NOT NULL)';
    END IF;

    SELECT COUNT (1) INTO v_cnt
      FROM ALL_TAB_COLUMNS
     WHERE OWNER = 'HRM' AND TABLE_NAME = 'EMP_SERVICE_BENEFIT' AND COLUMN_NAME = 'NOTICE_STAMP_AMT';
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'ALTER TABLE HRM.EMP_SERVICE_BENEFIT ADD (NOTICE_STAMP_AMT NUMBER(10,2) DEFAULT 10 NOT NULL)';
    END IF;

    SELECT COUNT (1) INTO v_cnt
      FROM ALL_TAB_COLUMNS
     WHERE OWNER = 'HRM' AND TABLE_NAME = 'EMP_SERVICE_BENEFIT' AND COLUMN_NAME = 'NOTICE_NET_PAY';
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'ALTER TABLE HRM.EMP_SERVICE_BENEFIT ADD (NOTICE_NET_PAY NUMBER(16,2) DEFAULT 0 NOT NULL)';
    END IF;
END;
/

-- 2. Temporarily disable protection trigger to backfill existing rows
ALTER TRIGGER HRM.TRG_EMP_SB_PROTECT_FINAL DISABLE;

UPDATE HRM.EMP_SERVICE_BENEFIT
   SET NOTICE_PAY_MONTHS   = 2,
       NOTICE_TOTAL_SALARY = ROUND (NVL (ABASIC, 0) * 2),
       NOTICE_STAMP_AMT    = CASE WHEN ROUND (NVL (ABASIC, 0) * 2) > 10 THEN 10 ELSE 0 END,
       NOTICE_NET_PAY      = ROUND (NVL (ABASIC, 0) * 2)
                             - CASE WHEN ROUND (NVL (ABASIC, 0) * 2) > 10 THEN 10 ELSE 0 END
 WHERE NOTICE_TOTAL_SALARY = 0
   AND NVL (ABASIC, 0) > 0;

COMMIT;

-- 3. Update CHECK constraints to allow < 3 months service for Notice Pay
DECLARE
    v_cnt   NUMBER;
BEGIN
    SELECT COUNT (1) INTO v_cnt
      FROM ALL_CONSTRAINTS
     WHERE OWNER = 'HRM' AND TABLE_NAME = 'EMP_SERVICE_BENEFIT' AND CONSTRAINT_NAME = 'CK_EMP_SB_MONTHS';
    IF v_cnt > 0 THEN
        EXECUTE IMMEDIATE 'ALTER TABLE HRM.EMP_SERVICE_BENEFIT DROP CONSTRAINT CK_EMP_SB_MONTHS';
    END IF;
    EXECUTE IMMEDIATE 'ALTER TABLE HRM.EMP_SERVICE_BENEFIT ADD CONSTRAINT CK_EMP_SB_MONTHS CHECK (SERVICE_MONTHS >= 0)';

    SELECT COUNT (1) INTO v_cnt
      FROM ALL_CONSTRAINTS
     WHERE OWNER = 'HRM' AND TABLE_NAME = 'EMP_SERVICE_BENEFIT' AND CONSTRAINT_NAME = 'CK_EMP_SB_NOTICE_MONTHS';
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'ALTER TABLE HRM.EMP_SERVICE_BENEFIT ADD CONSTRAINT CK_EMP_SB_NOTICE_MONTHS CHECK (NOTICE_PAY_MONTHS >= 0)';
    END IF;

    SELECT COUNT (1) INTO v_cnt
      FROM ALL_CONSTRAINTS
     WHERE OWNER = 'HRM' AND TABLE_NAME = 'EMP_SERVICE_BENEFIT' AND CONSTRAINT_NAME = 'CK_EMP_SB_NOTICE_NET';
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'ALTER TABLE HRM.EMP_SERVICE_BENEFIT ADD CONSTRAINT CK_EMP_SB_NOTICE_NET CHECK (NOTICE_NET_PAY >= 0)';
    END IF;
END;
/

-- 4. Recreate protection trigger locking Option 1, Option 2, and Notice Pay columns on FINAL records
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

ALTER TRIGGER HRM.TRG_EMP_SB_PROTECT_FINAL ENABLE;
