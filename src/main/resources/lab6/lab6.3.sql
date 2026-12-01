DROP PROCEDURE IF EXISTS transfer_birds;

CREATE OR REPLACE PROCEDURE transfer_birds(
    IN p_bird_ids integer[],
    IN p_buyer_id integer,
    IN p_employee_id integer,
    IN p_paid boolean,
    IN p_conditions text,
    OUT p_contract_ids integer[],
    OUT p_count integer,
    IN p_date date DEFAULT current_date
)
    LANGUAGE plpgsql
AS
$$
DECLARE
    v_bird    integer;
    v_row_id  integer;
    v_pair_id integer;
    v_type    varchar;
BEGIN
    FOREACH v_bird IN ARRAY p_bird_ids
        LOOP
            IF NOT EXISTS (SELECT 1
                           FROM bird b
                           WHERE b.bird_id = v_bird
                             AND b.status = 'на ферме') THEN
                RAISE EXCEPTION 'Птица % не на ферме', v_bird;
            END IF;

            IF EXISTS (SELECT 1
                       FROM transfer_contract tc
                       WHERE tc.bird_id = v_bird
                         AND tc.status = 'действует') THEN
                RAISE EXCEPTION 'У птицы % есть незавершенный договор', v_bird;
            END IF;

            IF EXISTS (SELECT 1
                       FROM treatment t
                       WHERE t.bird_id = v_bird
                         AND t.end_date >= p_date) THEN
                RAISE EXCEPTION 'У птицы % есть не завершеннное лечение', v_bird;
            END IF;

            IF EXISTS (SELECT 1
                       FROM flight_participation fp
                                JOIN flight f ON f.flight_id = fp.flight_id
                       WHERE fp.bird_id = v_bird
                         AND fp.status = 'заявлена'
                         AND f.status = 'запланирован') THEN
                RAISE EXCEPTION 'Птица % заявлена в полёт', v_bird;
            END IF;
        END LOOP;

    IF p_paid THEN
        v_type := 'продажа';
    ELSE
        v_type := 'безвозмездная передача';
    END IF;

    p_contract_ids := '{}';

    FOREACH v_bird IN ARRAY p_bird_ids
        LOOP
            INSERT INTO transfer_contract (bird_id, buyer_id, employee_id, type,
                                           start_date, end_date, conditions, status)
            VALUES (v_bird, p_buyer_id, p_employee_id, v_type,
                    p_date, p_date, p_conditions, 'исполнен')
            RETURNING contract_id INTO v_row_id;

            p_contract_ids := p_contract_ids || v_row_id;
        END LOOP;

    FOR v_pair_id IN
        UPDATE breeding_pair
            SET end_date = p_date
            WHERE (male_id = ANY (p_bird_ids) OR female_id = ANY (p_bird_ids))
                AND start_date <= p_date
                AND (end_date IS NULL OR end_date > p_date)
            RETURNING pair_id
        LOOP
            RAISE NOTICE 'Пара % прекращена %: птица передана по договору',
                v_pair_id, p_date;
        END LOOP;

    DELETE
    FROM movement
    WHERE bird_id = ANY (p_bird_ids)
      AND date > p_date;

    UPDATE bird
    SET status    = 'передана',
        left_date = p_date
    WHERE bird_id = ANY (p_bird_ids);

    p_count := cardinality(p_bird_ids);
END;
$$;

--позитив

BEGIN;

CALL transfer_birds(ARRAY [167], 5, 2, true, 'Цена 5000 руб.', NULL, NULL);

SELECT bird_id, type, start_date, status, conditions
FROM transfer_contract
WHERE bird_id = 167;

SELECT bird_id, status, left_date
FROM bird
WHERE bird_id = 167;

ROLLBACK;


--негатив

BEGIN;
CALL transfer_birds(ARRAY [167, 4], 5, 2, true, NULL, NULL, NULL);
ROLLBACK;

SELECT bird_id, status
FROM bird
WHERE bird_id = 167;
SELECT count(*) AS contracts_167
FROM transfer_contract
WHERE bird_id = 167;



BEGIN;

SELECT pair_id, male_id, female_id, end_date
FROM breeding_pair
WHERE pair_id IN (150, 179);

CALL transfer_birds(ARRAY[253, 65], 5, 2, false, NULL, NULL, NULL);

SELECT contract_id, bird_id, type, status
FROM transfer_contract
WHERE bird_id IN (253, 65)
  AND status = 'исполнен';

SELECT pair_id, male_id, female_id, end_date
FROM breeding_pair
WHERE pair_id IN (150, 179);

SELECT bird_id, status, left_date
FROM bird
WHERE bird_id IN (253, 65);

ROLLBACK;

