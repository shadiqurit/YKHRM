/* ============================================================================
   04_MIGRATE_OPTION2_AND_3MONTHS.sql
   Safe upgrade script for an EXISTING database where HRM.EMP_SERVICE_BENEFIT
   was already created using the earlier schema.
   - Adds SERVICE_MONTHS, OPT2_TOTAL_BENEFIT, OPT2_STAMP_AMT, OPT2_PAYABLE_AMT
   - Updates check constraints to allow 3-11 months service (SERVICE_YEARS >= 0,
     SERVICE_MONTHS >= 3)
   - Backfills SERVICE_MONTHS and Option 2 amounts on existing rows
   - Updates protection trigger HRM.TRG_EMP_SB_PROTECT_FINAL to lock both
     Option 1 and Option 2 columns on FINAL records

   After running this script, re-run:
     1) sql/02_V_EMP_SERVICE_BENEFIT.sql
     2) sql/03_PKG_SERVICE_BENEFIT.sql
   ============================================================================ */

-- 1. Add new columns if not already present
DECLARE
    v_cnt   NUMBER;
BEGIN
    SELECT COUNT (1) INTO v_cnt
      FROM ALL_TAB_COLUMNS
     WHERE OWNER = 'HRM' AND TABLE_NAME = 'EMP_SERVICE_BENEFIT' AND COLUMN_NAME = 'SERVICE_MONTHS';
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'ALTER TABLE HRM.EMP_SERVICE_BENEFIT ADD (SERVICE_MONTHS NUMBER(5) DEFAULT 0 NOT NULL)';
    END IF;

    SELECT COUNT (1) INTO v_cnt
      FROM ALL_TAB_COLUMNS
     WHERE OWNER = 'HRM' AND TABLE_NAME = 'EMP_SERVICE_BENEFIT' AND COLUMN_NAME = 'OPT2_TOTAL_BENEFIT';
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'ALTER TABLE HRM.EMP_SERVICE_BENEFIT ADD (OPT2_TOTAL_BENEFIT NUMBER(16,2) DEFAULT 0 NOT NULL)';
    END IF;

    SELECT COUNT (1) INTO v_cnt
      FROM ALL_TAB_COLUMNS
     WHERE OWNER = 'HRM' AND TABLE_NAME = 'EMP_SERVICE_BENEFIT' AND COLUMN_NAME = 'OPT2_STAMP_AMT';
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'ALTER TABLE HRM.EMP_SERVICE_BENEFIT ADD (OPT2_STAMP_AMT NUMBER(10,2) DEFAULT 10 NOT NULL)';
    END IF;

    SELECT COUNT (1) INTO v_cnt
      FROM ALL_TAB_COLUMNS
     WHERE OWNER = 'HRM' AND TABLE_NAME = 'EMP_SERVICE_BENEFIT' AND COLUMN_NAME = 'OPT2_PAYABLE_AMT';
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'ALTER TABLE HRM.EMP_SERVICE_BENEFIT ADD (OPT2_PAYABLE_AMT NUMBER(16,2) DEFAULT 0 NOT NULL)';
    END IF;
END;
/

-- 2. Temporarily disable protection trigger to backfill existing rows
ALTER TRIGGER HRM.TRG_EMP_SB_PROTECT_FINAL DISABLE;

UPDATE HRM.EMP_SERVICE_BENEFIT
   SET SERVICE_MONTHS     = GREATEST (3, FLOOR (MONTHS_BETWEEN (LAST_WORKING_DAY, JOINING_DATE))),
       OPT2_TOTAL_BENEFIT = CASE
                                WHEN SERVICE_YEARS = 0 THEN ROUND (ABASIC)
                                ELSE ROUND (SERVICE_YEARS * ABASIC)
                            END,
       OPT2_STAMP_AMT     = CASE
                                WHEN (CASE WHEN SERVICE_YEARS = 0 THEN ROUND (ABASIC) ELSE ROUND (SERVICE_YEARS * ABASIC) END) > 10
                                THEN 10
                                ELSE 0
                            END,
       OPT2_PAYABLE_AMT   = (CASE WHEN SERVICE_YEARS = 0 THEN ROUND (ABASIC) ELSE ROUND (SERVICE_YEARS * ABASIC) END)
                            - CASE
                                  WHEN (CASE WHEN SERVICE_YEARS = 0 THEN ROUND (ABASIC) ELSE ROUND (SERVICE_YEARS * ABASIC) END) > 10
                                  THEN 10
                                  ELSE 0
                              END
 WHERE SERVICE_MONTHS = 0
    OR OPT2_TOTAL_BENEFIT = 0;

COMMIT;

-- 3. Update CHECK constraints to allow 3-11 months service (SERVICE_YEARS >= 0)
DECLARE
    v_cnt   NUMBER;
BEGIN
    SELECT COUNT (1) INTO v_cnt
      FROM ALL_CONSTRAINTS
     WHERE OWNER = 'HRM' AND TABLE_NAME = 'EMP_SERVICE_BENEFIT' AND CONSTRAINT_NAME = 'CK_EMP_SB_YEARS';
    IF v_cnt > 0 THEN
        EXECUTE IMMEDIATE 'ALTER TABLE HRM.EMP_SERVICE_BENEFIT DROP CONSTRAINT CK_EMP_SB_YEARS';
    END IF;
    EXECUTE IMMEDIATE 'ALTER TABLE HRM.EMP_SERVICE_BENEFIT ADD CONSTRAINT CK_EMP_SB_YEARS CHECK (SERVICE_YEARS >= 0)';

    SELECT COUNT (1) INTO v_cnt
      FROM ALL_CONSTRAINTS
     WHERE OWNER = 'HRM' AND TABLE_NAME = 'EMP_SERVICE_BENEFIT' AND CONSTRAINT_NAME = 'CK_EMP_SB_MONTHS';
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'ALTER TABLE HRM.EMP_SERVICE_BENEFIT ADD CONSTRAINT CK_EMP_SB_MONTHS CHECK (SERVICE_MONTHS >= 3)';
    END IF;

    SELECT COUNT (1) INTO v_cnt
      FROM ALL_CONSTRAINTS
     WHERE OWNER = 'HRM' AND TABLE_NAME = 'EMP_SERVICE_BENEFIT' AND CONSTRAINT_NAME = 'CK_EMP_SB_OPT2_PAYABLE';
    IF v_cnt = 0 THEN
        EXECUTE IMMEDIATE 'ALTER TABLE HRM.EMP_SERVICE_BENEFIT ADD CONSTRAINT CK_EMP_SB_OPT2_PAYABLE CHECK (OPT2_PAYABLE_AMT >= 0)';
    END IF;
END;
/

-- 4. Recreate protection trigger locking BOTH Option 1 and Option 2 columns on FINAL records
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
