CREATE OR REPLACE FUNCTION check_movement()
    RETURNS trigger
    LANGUAGE plpgsql
AS
$$
DECLARE
    v_number   varchar;
    v_status   varchar;
    v_capacity integer;
    v_quar_end date;
    v_count    integer;
BEGIN
    SELECT e.number, e.status, e.capacity
    INTO v_number, v_status, v_capacity
    FROM enclosure e
    WHERE enclosure_id = NEW.to_enclosure_id;

    IF v_status IN ('общий', 'племенной') THEN
        SELECT q.end_date
        INTO v_quar_end
        FROM quarantine q
        WHERE q.bird_id = NEW.bird_id
          AND q.start_date <= NEW.date
          AND (q.end_date IS NULL OR q.end_date > NEW.date);

        IF FOUND THEN
            RAISE EXCEPTION 'Птица % не может попасть в вольер %, находится на карантине до %', NEW.bird_id, v_number, COALESCE(v_quar_end::text, 'не завершён');
        END IF;
    END IF;


    WITH stays AS (SELECT m.bird_id,
                          m.to_enclosure_id                                                                 AS enclosure_id,
                          m.date                                                                            AS from_d,
                          COALESCE(LEAD(m.date) OVER (PARTITION BY m.bird_id ORDER BY m.date), b.left_date) AS to_d
                   FROM movement m
                            JOIN bird b ON m.bird_id = b.bird_id
                   WHERE m.movement_id <> NEW.movement_id
                     AND m.bird_id <> NEW.bird_id)

    SELECT COUNT(*)
    INTO v_count
    FROM stays s
    WHERE s.enclosure_id = NEW.to_enclosure_id
      AND s.from_d <= NEW.date
      AND (s.to_d IS NULL OR s.to_d > NEW.date);

    IF v_count + 1 > v_capacity THEN
        RAISE EXCEPTION 'Птица % не может попасть в вольер %, так как он переполнен', NEW.bird_id, v_number;
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_check_movement
    BEFORE INSERT OR UPDATE OF bird_id, to_enclosure_id, date
    ON movement
    FOR EACH ROW
EXECUTE FUNCTION check_movement();
--позитив

BEGIN;

INSERT INTO movement (bird_id, to_enclosure_id, employee_id, date)
VALUES (167, 18, 1, '2026-12-01');

SELECT m.bird_id, e.number, m.date
FROM movement m
         JOIN enclosure e ON e.enclosure_id = m.to_enclosure_id
WHERE m.bird_id = 167
  AND m.date = '2026-12-01';

ROLLBACK;

--негатив

BEGIN;

INSERT INTO movement (bird_id, to_enclosure_id, employee_id, date)
VALUES (5, 2, 1, '2023-05-29');

ROLLBACK;
--граница

BEGIN;


INSERT INTO movement (bird_id, to_enclosure_id, employee_id, date)
SELECT bird_id, 18, 1, '2026-12-01'
FROM bird
WHERE status = 'на ферме'
ORDER BY bird_id
LIMIT 10;

SELECT count(*) AS birds_in_v01
FROM movement
WHERE to_enclosure_id = 18
  AND date = '2026-12-01';

-- 11 птица - на одну больше вместимости
INSERT INTO movement (bird_id, to_enclosure_id, employee_id, date)
SELECT bird_id, 18, 1, '2026-12-01'
FROM bird
WHERE status = 'на ферме'
ORDER BY bird_id
OFFSET 10 LIMIT 1;

ROLLBACK;