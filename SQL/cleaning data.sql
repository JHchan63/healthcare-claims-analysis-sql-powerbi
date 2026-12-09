select * from claims; -- 440 rows data

select * from members; -- 100 rows data

select * from claims
where
claim_id is null or claim_id = '' or
member_id is null or member_id = '' or
provider_id is null or provider_id = '' or
claim_date is null or 
claim_type is null or claim_type = '' or
cpt_code is null or cpt_code = '' or
icd_code is null or icd_code = '' or
billed_amount is null or billed_amount = '' or 
billed_amount = 0 or
paid_amount is null or paid_amount = '' or
paid_amount = 0 ; -- 2 rows 0 paid_amount and 2 rows cpt_code 0 

select * from members 
where
member_id is null or member_id = 0 or
member_id = '' or
member_age is null or member_age = 0 or
member_age = '' or
member_gender is null or member_gender = '' or
plan_type is null or plan_type = '' or
enrollment_start_date is null or 
enrollment_end_date is null 
; -- 15 rows enrollment_end_date is '' data means 15members still active members

UPDATE members
SET enrollment_end_date = NULL
WHERE TRIM(enrollment_end_date) = '';

UPDATE members
SET 
    enrollment_start_date = STR_TO_DATE(enrollment_start_date, '%m/%d/%Y'),
    enrollment_end_date   = STR_TO_DATE(enrollment_end_date, '%m/%d/%Y');
    
ALTER TABLE members
    MODIFY COLUMN enrollment_start_date DATE,
    MODIFY COLUMN enrollment_end_date DATE; -- convert data type text to date 

UPDATE claims
SET 
	claim_date = STR_TO_DATE(claim_date, '%m/%d/%Y');
	
ALTER TABLE claims
	MODIFY COLUMN claim_date DATE; -- convert data type text to date 

 ALTER TABLE claims
    MODIFY COLUMN provider_id VARCHAR(20),
    MODIFY COLUMN claim_type VARCHAR(30),
    MODIFY COLUMN cpt_code VARCHAR(10),
    MODIFY COLUMN icd_code VARCHAR(20);

ALTER TABLE members
    MODIFY COLUMN member_gender VARCHAR(10),
    MODIFY COLUMN plan_type VARCHAR(20);

SET SQL_SAFE_UPDATES = 0;

UPDATE claims
SET cpt_code = NULL
WHERE cpt_code = '0';

SET SQL_SAFE_UPDATES = 1;

SELECT 
    cpt_code, 
    LENGTH(cpt_code) AS code_length,
    COUNT(*) AS claim_count,
    SUM(paid_amount) AS total_paid
FROM claims
WHERE cpt_code IS NOT NULL 
  AND LENGTH(cpt_code) <> 5
GROUP BY cpt_code, LENGTH(cpt_code)
ORDER BY total_paid DESC; -- checking cpt_code that not 5 letters, 30 rows cpt_code is not under 5letters

SET SQL_SAFE_UPDATES = 0;

UPDATE claims
SET cpt_code = LPAD(cpt_code, 5, '0')
WHERE cpt_code IS NOT NULL
  AND LENGTH(cpt_code) < 5;-- 70rows claim update 123 to 00123, since checking raw data is 00123

UPDATE claims
SET cpt_code = '0210090'
WHERE cpt_code = '210090'; -- anomaly cpt_code

SET SQL_SAFE_UPDATES = 1;

select icd_code
from claims
group by icd_code
order by icd_code; -- checking icd_code type

SELECT *
FROM claims
WHERE icd_code IN ('A123', 'A123.4', 'A12.3')
ORDER BY icd_code, claim_id; -- checking claim type for A123, A123.4, A12.3

SELECT 
    icd_code,
    COUNT(*) AS claim_count,
    SUM(paid_amount) AS total_paid
FROM claims
WHERE icd_code IS NOT NULL
  AND icd_code NOT REGEXP '^[A-Z][0-9][0-9A-Z](\\.[A-Z0-9]{1,4})?$'
GROUP BY icd_code; -- checking icd_code with not standard coding with result 2 row of A123.4 & A123 

UPDATE claims
SET icd_code = 'A12.3'
WHERE icd_code = 'A123'; 
-- standardize A123 to A12.3 due to same claim type & provider id
-- keep A123.4 as different provider id and without guesing the icd_code 

select claim_id, count(*) as duplicate_count
from claims
group by claim_id
having count(*) > 1; -- no duplicate





 