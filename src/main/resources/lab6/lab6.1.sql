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

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_check_movement
    BEFORE INSERT OR UPDATE OF bird_id, to_enclosure_id, date
    ON movement
    FOR EACH ROW
EXECUTE FUNCTION check_movement();


INSERT INTO movement (bird_id, to_enclosure_id, employee_id, date)
VALUES (5, 2, 1, '2023-05-29');


SELECT tgname FROM pg_trigger WHERE NOT tgisinternal;