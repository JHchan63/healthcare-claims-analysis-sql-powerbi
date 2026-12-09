select * from claims; 

select * from members;

select claim_type, sum(billed_amount) as total_billed_amount,
sum(paid_amount) as total_paid_amount,
count(claim_id) as number_of_claims
from claims
group by claim_type
order by total_billed_amount desc;
-- 1) total 5 type of claim and 'Inpatient claim' is the most expensive bill amount (1,456,302 USD) 
--    & paid amount (1,074,056 USD)
-- 2) Outpatient claim have the large number of claims (105's claims)

select cpt_code, sum(paid_amount) as total_paid_amount
from claims
group by cpt_code
order by total_paid_amount desc
limit 10; -- top 10 paid amount for cpt_code, cpt_code '67890' have highest paid amount (242,735 USD)

select icd_code, sum(paid_amount) as total_paid_amount
from claims
group by icd_code
order by total_paid_amount desc
limit 10; -- top 10 paid amount for icd_code, icd_code 'I10' have highest paid amount (249,766 USD)

select cpt_code, paid_amount
from claims
where paid_amount > (select (sum(paid_amount)/count(claim_id)) as average_paid_per_claim from claims)
order by paid_amount desc
; -- result 139 claims have higher than avg paid per claim (3,481 USD) 
-- highest cpt_code (45678) have highest paid amount per claim (35,000 USD) 

select member_id, sum(paid_amount) as total_paid_amount
from claims
group by member_id
order by total_paid_amount desc
limit 10; 
-- top 10 member with high total paid amount 
-- member id '6' have highest total paid amount (43,300 USD)

select member_id, claim_type, paid_amount
from claims
where member_id in (6,32,58,82,28,20,71,1,36,8)
order by sum(paid_amount) over (partition by member_id) desc, paid_amount desc;
-- top 1 member's (member ID - 6) highest bill type is in Inpatient with 31,500 USD 

select c.claim_id, c.member_id, c.claim_date, m.enrollment_start_date, m.enrollment_end_date, c.billed_amount, c.paid_amount,
case 
	when m.member_id is null then 'Invalid - Member Not Found'
    when c.claim_date < m.enrollment_start_date then 'Invalid - Before Enrollment'
    when m.enrollment_end_date is not null and c.claim_date > m.enrollment_end_date then 'Invalid - After Termination'
    else 'Valid'
    end as claim_validity
from claims c
left join members m
	on c.member_id = m.member_id
having claim_validity not in ('Valid');
-- checking the bills is valid or not based on the members table date validity, result 261 bills is invalid

select 
count(*) as invalid_bill_count,
sum(c.billed_amount) as total_invalid_bill,
sum(c.paid_amount) as total_invalid_paid
from claims c
left join members m
	on c.member_id = m.member_id
where m.member_id is null or
	c.claim_date < m.enrollment_start_date or
    (m.enrollment_end_date IS NOT NULL AND c.claim_date > m.enrollment_end_date);
-- total number 261 invalid bills, 1,114,115 USD invalid bill & 819,889 USD invalid paid

select ((819889/sum(paid_amount))*100) as percentage_invalid_paid
from claims; -- 53.53% of invalid paid based on total paid


select 
ROUND( COUNT(CASE 
			  WHEN m.member_id IS NULL
              OR c.claim_date < m.enrollment_start_date
              OR (m.enrollment_end_date IS NOT NULL AND c.claim_date > m.enrollment_end_date)
            THEN 1 
            END) * 100.0 / COUNT(*), 2) AS percentage_invalid_bills
FROM claims c
LEFT JOIN members m
    ON c.member_id = m.member_id; -- 59.32% invalid billed based on total billed


select c.member_id, sum(c.paid_amount) as total_paid_amount
from claims c
left join members m
	on c.member_id = m.member_id
where m.member_id is not null or
	c.claim_date >= m.enrollment_start_date and
    (m.enrollment_end_date IS NULL AND c.claim_date <= m.enrollment_end_date)
group by c.member_id
order by total_paid_amount desc
limit 10; 
-- top 10 member with high total paid amount (with valid billed)
-- member id '6' have highest total paid amount (43,300 USD) (with valid billed)
-- same result as previous unchecked valid or invalid billed

select (paid_amount/billed_amount) as claim_paid_ratio
from claims;

select avg(paid_amount/billed_amount) as avg_claim_paid_ratio
from claims; -- 0.83 avg claim paid ratio for this claims table means around 83% bill have been approved

select 
claim_type,
avg(paid_amount/billed_amount) as avg_claim_paid_ratio
from claims
group by claim_type;
-- 0.8348 (Outpatient), 0.7554 (Inpatient), 0.9148 (Lab), 0.8892 (Pharmacy), 0.7849 (Emergency)

select 
provider_id,
avg(paid_amount/billed_amount) as avg_claim_paid_ratio
from claims
group by provider_id; -- 102 different provider id & its avg_paid_ratio


select
cpt_code,
avg(paid_amount/billed_amount) as avg_claim_paid_ratio
from claims
group by cpt_code; -- 125 different cpt_code & its avg_paid_ratio

SELECT
    COUNT(CASE WHEN paid_amount = 0 THEN 1 END) AS zero_paid_claims,
    COUNT(CASE WHEN paid_amount > billed_amount THEN 1 END) AS overpaid_claims,
    MIN(paid_amount / billed_amount) AS min_ratio,
    MAX(paid_amount / billed_amount) AS max_ratio
FROM claims
WHERE billed_amount > 0; 
-- checking whether got overpaid claims (result: 2 zero paid claims and 0 overpaid claims)


