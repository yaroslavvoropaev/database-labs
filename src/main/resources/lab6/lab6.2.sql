CREATE OR REPLACE FUNCTION check_pair()
    RETURNS trigger
    LANGUAGE plpgsql
AS
$$
DECLARE
    v_pair      integer;
    v_start     date;
    v_end       date;
    m_father_id integer;
    m_mother_id integer;
    f_father_id integer;
    f_mother_id integer;
    v_check     boolean;
BEGIN
    SELECT p.pair_id, p.start_date, p.end_date
    INTO v_pair, v_start, v_end
    FROM breeding_pair p
    WHERE p.pair_id <> NEW.pair_id
      AND (p.male_id = NEW.male_id OR p.female_id = NEW.female_id)
      AND (NEW.end_date IS NULL OR p.start_date <= NEW.end_date)
      AND (NEW.start_date <= p.end_date OR p.end_date IS NULL);

    IF FOUND THEN
        RAISE EXCEPTION 'Племенная пара % не может быть зарегестрирована, так как птицы участывают в других плпеменных парах', NEW.pair_id;
    END IF;

    SELECT m.father_id, m.mother_id, f.father_id, f.mother_id
    INTO m_father_id, m_mother_id, f_father_id, f_mother_id
    FROM bird m,
         bird f
    WHERE m.bird_id = NEW.male_id
      AND f.bird_id = NEW.female_id;

    v_check := NEW.approved_by IS NULL
        AND (TG_OP = 'INSERT'
            OR NEW.male_id <> OLD.male_id
            OR NEW.female_id <> OLD.female_id
            OR OLD.approved_by IS NOT NULL);

    IF v_check AND (m_father_id = f_father_id OR m_mother_id = f_mother_id) THEN
        RAISE EXCEPTION 'Племенная пара % не может быть зарегестрирована, так как у них общий родитель', NEW.pair_id;
    END IF;

    IF v_check AND EXISTS (WITH RECURSIVE anc AS (SELECT b.bird_id AS root,
                                                         p.bird_id AS ancestor
                                                  FROM bird b
                                                           JOIN bird p ON p.bird_id IN (b.father_id, b.mother_id)
                                                  WHERE b.bird_id IN (NEW.male_id, NEW.female_id)

                                                  UNION

                                                  SELECT a.root,
                                                         p.bird_id
                                                  FROM anc a
                                                           JOIN bird c ON c.bird_id = a.ancestor
                                                           JOIN bird p ON p.bird_id IN (c.father_id, c.mother_id))

                           SELECT 1
                           FROM anc
                           WHERE (root = NEW.male_id AND ancestor = NEW.female_id)
                              OR (root = NEW.female_id AND ancestor = NEW.male_id)) THEN
        RAISE EXCEPTION 'Птицы % и % являются предком и потомком, нужно разрешение специалиста', NEW.male_id, NEW.female_id;
    END IF;

    RETURN NEW;
END;
$$;


CREATE OR REPLACE TRIGGER trg_check_pair
    BEFORE INSERT OR UPDATE OF male_id, female_id, start_date, end_date, approved_by
    ON breeding_pair
    FOR EACH ROW
EXECUTE FUNCTION check_pair();


--позитив

BEGIN;

INSERT INTO breeding_pair (male_id, female_id, start_date)
VALUES (167, 111, '2026-12-01');

SELECT male_id, female_id, start_date, end_date
FROM breeding_pair
WHERE male_id = 167
  AND female_id = 111;

ROLLBACK;

BEGIN;

INSERT INTO breeding_pair (male_id, female_id, start_date)
VALUES (1, 180, '2026-12-01');

ROLLBACK;


-- на грани

BEGIN;

-- исходная пара 114 для наглядности
SELECT pair_id, male_id, female_id, start_date, end_date
FROM breeding_pair
WHERE pair_id = 114;

INSERT INTO breeding_pair (male_id, female_id, start_date)
VALUES (45, 111, '2025-09-01');

INSERT INTO breeding_pair (male_id, female_id, start_date, end_date)
VALUES (45, 167, '2025-08-01', '2025-08-31');

ROLLBACK;


-- НОВЫЙ ПРИМЕР

BEGIN;

-- дед 1 и внучка 180
INSERT INTO breeding_pair (male_id, female_id, start_date)
VALUES (1, 180, '2026-12-10');

ROLLBACK;

SELECT bird_id, sex, father_id, mother_id
FROM bird
WHERE bird_id IN (1, 72, 180)
ORDER BY bird_id;