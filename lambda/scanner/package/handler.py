import os
import boto3
import datetime
import json

ec2 = boto3.client("ec2")
dynamodb = boto3.resource("dynamodb")

DDB_TABLE = os.environ.get("DDB_TABLE", "finops_resources")
DELETE_DAYS = int(os.environ.get("DELETE_DAYS", "10"))

table = dynamodb.Table(DDB_TABLE)

def lambda_handler(event, context):
    today = datetime.date.today()
    delete_after = (today + datetime.timedelta(days=DELETE_DAYS)).isoformat()

    # --- Unused EBS Volumes ---
    volumes = ec2.describe_volumes(Filters=[{"Name":"status","Values":["available"]}])["Volumes"]

    for v in volumes:
        vol_id = v["VolumeId"]

        # Tag resource
        ec2.create_tags(Resources=[vol_id], Tags=[
            {"Key":"CleanupCandidate", "Value":"True"},
            {"Key":"DeleteAfter", "Value": delete_after}
        ])

        # Record in DynamoDB
        table.put_item(Item={
            "resource_id": vol_id,
            "type": "ebs",
            "meta": json.dumps(v),
            "detected_on": today.isoformat(),
            "delete_after": delete_after
        })

    # --- Unassociated EIPs ---
    addrs = ec2.describe_addresses()["Addresses"]
    for a in addrs:
        if "AssociationId" not in a:  # unused
            alloc = a["AllocationId"]

            ec2.create_tags(Resources=[alloc], Tags=[
                {"Key":"CleanupCandidate","Value":"True"},
                {"Key":"DeleteAfter", "Value": delete_after}
            ])

            table.put_item(Item={
                "resource_id": alloc,
                "type": "eip",
                "meta": json.dumps(a),
                "detected_on": today.isoformat(),
                "delete_after": delete_after
            })

    return {"status": "scan complete"}
