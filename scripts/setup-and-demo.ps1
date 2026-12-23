# =====================================================================
# Smart Hospital - all commands in order (PowerShell)
# Run the sections one by one (copy/paste) so you can read each output.
# Prerequisites: Docker Desktop is open, AWS CLI v2 installed,
#                compose.yaml (Floci on port 4566) is in the current folder.
# =====================================================================

# ---------- 0) Start the AWS emulator (Floci) ----------
docker compose up -d

# ---------- 1) Environment (fake credentials + local endpoint) ----------
# NOTE: valid only in THIS PowerShell window. Re-run if you close it.
$env:AWS_ACCESS_KEY_ID="test"
$env:AWS_SECRET_ACCESS_KEY="test"
$env:AWS_DEFAULT_REGION="us-east-1"
$env:AWS_ENDPOINT_URL="http://localhost:4566"
$env:AWS_PAGER=""

# ---------- 2) Test the connection (no error = connected) ----------
aws s3 ls

# ---------- 3) IAM: users ----------
aws iam create-user --user-name TriageNurse
aws iam create-user --user-name ERStaff
aws iam create-user --user-name LabStaff
aws iam create-user --user-name PharmacyStaff

# ---------- 4) IAM: groups + membership ----------
aws iam create-group --group-name Nurses
aws iam create-group --group-name HospitalStaff
aws iam add-user-to-group --user-name TriageNurse   --group-name Nurses
aws iam add-user-to-group --user-name ERStaff       --group-name HospitalStaff
aws iam add-user-to-group --user-name LabStaff      --group-name HospitalStaff
aws iam add-user-to-group --user-name PharmacyStaff --group-name HospitalStaff

aws iam get-group --group-name Nurses
aws iam get-group --group-name HospitalStaff

# ---------- 5) IAM: policies (single quotes keep ${aws:username} literal) ----------
'{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":"s3:PutObject","Resource":"arn:aws:s3:::hospital-records/*"},{"Effect":"Allow","Action":"sns:Publish","Resource":"arn:aws:sns:us-east-1:000000000000:emergency-alerts"}]}' | Set-Content -Encoding ascii nurse-policy.json
aws iam put-group-policy --group-name Nurses --policy-name NursePolicy --policy-document file://nurse-policy.json

'{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":"s3:GetObject","Resource":"arn:aws:s3:::hospital-records/*"},{"Effect":"Allow","Action":["sqs:ReceiveMessage","sqs:DeleteMessage"],"Resource":"arn:aws:sqs:us-east-1:000000000000:${aws:username}Queue"}]}' | Set-Content -Encoding ascii staff-policy.json
aws iam put-group-policy --group-name HospitalStaff --policy-name StaffPolicy --policy-document file://staff-policy.json

aws iam get-group-policy --group-name Nurses --policy-name NursePolicy
aws iam get-group-policy --group-name HospitalStaff --policy-name StaffPolicy

# ---------- 6) S3 bucket ----------
aws s3 mb s3://hospital-records
aws s3 ls

# ---------- 7) SQS queues (one per department) + SNS topic ----------
aws sqs create-queue --queue-name ERStaffQueue
aws sqs create-queue --queue-name LabStaffQueue
aws sqs create-queue --queue-name PharmacyStaffQueue
aws sns create-topic --name emergency-alerts

# ---------- 8) Save addresses in variables ----------
$TOPIC="arn:aws:sns:us-east-1:000000000000:emergency-alerts"
$ARN1="arn:aws:sqs:us-east-1:000000000000:ERStaffQueue"
$ARN2="arn:aws:sqs:us-east-1:000000000000:LabStaffQueue"
$ARN3="arn:aws:sqs:us-east-1:000000000000:PharmacyStaffQueue"
$URL1="http://localhost:4566/000000000000/ERStaffQueue"
$URL2="http://localhost:4566/000000000000/LabStaffQueue"
$URL3="http://localhost:4566/000000000000/PharmacyStaffQueue"

# ---------- 9) Subscribe the 3 queues to the topic (Fan Out) ----------
aws sns subscribe --topic-arn $TOPIC --protocol sqs --notification-endpoint $ARN1
aws sns subscribe --topic-arn $TOPIC --protocol sqs --notification-endpoint $ARN2
aws sns subscribe --topic-arn $TOPIC --protocol sqs --notification-endpoint $ARN3
aws sns list-subscriptions-by-topic --topic-arn $TOPIC     # should list 3 subscriptions

# ---------- 10) Scenario: the nurse uploads the case and publishes the alert ----------
"TriageNurse: Critical Case ER-2026-001 needs urgent blood test and medication." | Set-Content -Encoding ascii case1.txt
aws s3 cp .\case1.txt s3://hospital-records/case1.txt
aws s3 ls s3://hospital-records/
aws sns publish --topic-arn $TOPIC --message "New critical case uploaded: s3://hospital-records/case1.txt"

# ---------- 11) Departments receive the alert and download the file ----------
aws sqs receive-message --queue-url $URL1
aws s3 cp s3://hospital-records/case1.txt .\ER-case1.txt

aws sqs receive-message --queue-url $URL2
aws s3 cp s3://hospital-records/case1.txt .\Lab-case1.txt

aws sqs receive-message --queue-url $URL3
aws s3 cp s3://hospital-records/case1.txt .\Pharmacy-case1.txt

# =====================================================================
# OPTIONAL: delete the message after handling it (Section 7).
# Copy the ReceiptHandle from the receive-message output of that queue.
# =====================================================================
# aws sqs delete-message --queue-url $URL1 --receipt-handle "PASTE_RECEIPT_HANDLE_HERE"

# =====================================================================
# OPTIONAL: clean up everything
# =====================================================================
# aws sns delete-topic --topic-arn $TOPIC
# aws sqs delete-queue --queue-url $URL1
# aws sqs delete-queue --queue-url $URL2
# aws sqs delete-queue --queue-url $URL3
# aws s3 rm s3://hospital-records --recursive
# aws s3 rb s3://hospital-records
# docker compose down
