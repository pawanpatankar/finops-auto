import os
import boto3
import datetime
import json

ec2 = boto3.client("ec2")
dynamodb = boto3.resource("dynamodb")

DDB_TABLE = os.environ.get("DDB_TABLE", "finops_resources")
table = dynamodb.Table(DDB_TABLE)

def lambda_handler(event, context):
    today = datetime.date.today()

    resp = table.scan()
    items = resp.get("Items", [])

    for item in items:
        rid = item["resource_id"]
        rtype = item["type"]
        delete_after = item.get("delete_after")

        if not delete_after:
            continue

        delete_date = datetime.datetime.strptime(delete_after, "%Y-%m-%d").date()

        if delete_date > today:
            continue  # not ready for deletion

        # Honor KEEP=True tag
        if rtype == "ebs":
            vol = ec2.describe_volumes(VolumeIds=[rid])["Volumes"][0]
            tags = {t["Key"]: t["Value"] for t in vol.get("Tags", [])}
            if tags.get("KEEP", "").lower() == "true":
                continue  # skip deletion

            ec2.delete_volume(VolumeId=rid)
            table.delete_item(Key={"resource_id": rid})

        elif rtype == "eip":
            try:
                ec2.release_address(AllocationId=rid)
                table.delete_item(Key={"resource_id": rid})
            except:
                pass

    return {"status": "clean complete"}
