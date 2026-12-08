CREATE OR REPLACE PROCEDURE register_brood(
    INOUT p_clutch_id integer,
    IN p_egg_ids integer[],
    IN p_rings varchar[],
    IN p_sexes varchar[],
    IN p_employee_id integer,
    OUT p_count integer,
    OUT p_bird_ids integer[],
    IN p_enclosure_id integer DEFAULT NULL,
    IN p_date date DEFAULT current_date
)
    LANGUAGE plpgsql
AS
$$
DECLARE
    v_pair_id       integer;
    v_clutch_encl   integer;
    v_clutch_status varchar;
    v_father        integer;
    v_mother        integer;
    v_breed         integer;
    v_enclosure     integer;
    v_number        varchar;
    v_capacity      integer;
    v_busy          integer;
    v_n             integer;
    v_bird_id       integer;
    i               integer;
BEGIN
    SELECT c.pair_id, c.enclosure_id, c.status
    INTO v_pair_id, v_clutch_encl, v_clutch_status
    FROM clutch c
    WHERE c.clutch_id = p_clutch_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Кладка % не найдена', p_clutch_id;
    END IF;

    IF v_clutch_status <> 'инкубация' THEN
        RAISE EXCEPTION 'Кладка % в статусе %, регистрация невозможна', p_clutch_id, v_clutch_status;
    END IF;

    SELECT bp.male_id, bp.female_id, f.breed_id
    INTO v_father, v_mother, v_breed
    FROM breeding_pair bp
             JOIN bird f ON f.bird_id = bp.female_id
    WHERE bp.pair_id = v_pair_id;

    v_n := COALESCE(cardinality(p_egg_ids), 0);

    IF v_n = 0 THEN
        RAISE EXCEPTION 'Не передано ни одного яйца';
    END IF;

    IF cardinality(p_rings) <> v_n
        OR cardinality(p_sexes) <> v_n THEN
        RAISE EXCEPTION 'Массивы яиц или номеров или пола разной длины';
    END IF;

    IF v_n <> (SELECT COUNT(DISTINCT x) FROM unnest(p_egg_ids) AS x) THEN
        RAISE EXCEPTION 'В массиве повторяются яйца';
    END IF;

    IF v_n <> (SELECT COUNT(DISTINCT x) FROM unnest(p_rings) AS x) THEN
        RAISE EXCEPTION 'В массиве повторяются кольцевые номера';
    END IF;

    FOR i IN 1 .. v_n
        LOOP
            IF EXISTS (SELECT 1
                       FROM bird b
                       WHERE b.egg_id = p_egg_ids[i]) THEN
                RAISE EXCEPTION 'По яйцу % птенец уже зарегистрирован', p_egg_ids[i];
            END IF;

            IF EXISTS (SELECT 1
                       FROM bird b
                       WHERE b.ring_number = p_rings[i]) THEN
                RAISE EXCEPTION 'Кольцевой номер % уже занят', p_rings[i];
            END IF;
        END LOOP;

    v_enclosure := COALESCE(p_enclosure_id, v_clutch_encl);

    SELECT e.number, e.capacity
    INTO v_number, v_capacity
    FROM enclosure e
    WHERE e.enclosure_id = v_enclosure;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Вольер % не найден', v_enclosure;
    END IF;

    WITH stays AS (SELECT m.to_enclosure_id                                                                 AS enclosure_id,
                          m.date                                                                            AS from_d,
                          COALESCE(LEAD(m.date) OVER (PARTITION BY m.bird_id ORDER BY m.date), b.left_date) AS to_d
                   FROM movement m
                            JOIN bird b ON b.bird_id = m.bird_id)

    SELECT COUNT(*)
    INTO v_busy
    FROM stays s
    WHERE s.enclosure_id = v_enclosure
      AND s.from_d <= p_date
      AND (s.to_d IS NULL OR s.to_d > p_date);

    IF v_busy + v_n > v_capacity THEN
        RAISE EXCEPTION 'В Вольере % не хватает мест', v_number;
    END IF;

    p_bird_ids := '{}';

    FOR i IN 1 .. v_n
        LOOP
            INSERT INTO bird (ring_number, sex, birth_date, egg_id, breed_id, father_id, mother_id)
            VALUES (p_rings[i], p_sexes[i], p_date, p_egg_ids[i], v_breed, v_father, v_mother)
            RETURNING bird_id INTO v_bird_id;

            INSERT INTO movement (bird_id, from_enclosure_id, to_enclosure_id, employee_id, date)
            VALUES (v_bird_id, NULL, v_enclosure, p_employee_id, p_date);

            p_bird_ids := p_bird_ids || v_bird_id;
        END LOOP;

    UPDATE clutch
    SET status = 'завершена'
    WHERE clutch_id = p_clutch_id;

    p_count := v_n;
END;
$$;

--негатив

BEGIN;

INSERT INTO clutch (clutch_id, pair_id, enclosure_id, date, egg_count, status)
    OVERRIDING SYSTEM VALUE
VALUES (1000, 150, 9, '2026-11-10', 1, 'инкубация');

INSERT INTO egg (egg_id, clutch_id, date)
    OVERRIDING SYSTEM VALUE
VALUES (1001, 1000, '2026-11-10');

CALL register_brood(1000, ARRAY[1001], ARRAY['LN-11'], ARRAY['М'], 2, NULL, NULL);

ROLLBACK;


--позитив

BEGIN;

INSERT INTO clutch (clutch_id, pair_id, enclosure_id, date, egg_count, status)
    OVERRIDING SYSTEM VALUE
VALUES (1000, 150, 9, '2026-11-10', 2, 'инкубация');

INSERT INTO egg (egg_id, clutch_id, date)
    OVERRIDING SYSTEM VALUE
VALUES (1001, 1000, '2026-11-10'),
       (1002, 1000, '2026-11-12');

CALL register_brood(1000, ARRAY[1001, 1002], ARRAY['ZZ-97', 'ZZ-98'], ARRAY['М', 'Ж'], 2, NULL, NULL);

SELECT b.bird_id, b.ring_number, b.sex, b.father_id, b.mother_id, b.breed_id, e.number AS enclosure
FROM bird b
         JOIN movement m ON m.bird_id = b.bird_id
         JOIN enclosure e ON e.enclosure_id = m.to_enclosure_id
WHERE b.egg_id IN (1001, 1002)
ORDER BY b.bird_id;

SELECT clutch_id, status FROM clutch WHERE clutch_id = 1000;

ROLLBACK;