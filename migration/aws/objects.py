"""동결된 S3 호환 원본에서 전용 비공개 S3 검증 버킷으로 복사한다."""
import argparse
import hashlib
import os
import re
from contextlib import closing
from tempfile import TemporaryFile


def digest(body, spool=None):
    h = hashlib.sha256()
    size = 0
    with closing(body):
        while chunk := body.read(1024 * 1024):
            h.update(chunk)
            size += len(chunk)
            if spool is not None:
                spool.write(chunk)
    return size, h.digest()


def inventory(client, bucket):
    pages = client.get_paginator("list_objects_v2").paginate(Bucket=bucket)
    return {item["Key"]: (item["Size"], item["ETag"]) for page in pages
            for item in page.get("Contents", [])}


def transfer(src, dst, origin, target, copy=False):
    if origin == target or not target.endswith("-rehearsal"):
        raise ValueError("전용 검증 버킷이 필요합니다")
    before = inventory(src, origin)
    existing = inventory(dst, target)
    if not before or set(existing) - set(before):
        raise ValueError("빈 원본 또는 대상에 예상하지 않은 객체가 있습니다")
    copied = 0
    for key, (size, etag) in before.items():
        with TemporaryFile() as spool:
            obj = src.get_object(Bucket=origin, Key=key, IfMatch=etag)
            actual = digest(obj["Body"], spool)
            if actual[0] != size:
                raise ValueError("원본 길이 불일치")
            if key not in existing:
                if not copy:
                    raise ValueError("대상 객체 누락")
                if size > 5_000_000_000:
                    raise ValueError("대용량 객체는 별도 멀티파트 복사 필요")
                spool.seek(0)
                meta = {k: obj[k] for k in ("ContentType", "ContentEncoding", "ContentDisposition",
                                             "CacheControl", "Metadata") if k in obj}
                dst.put_object(Bucket=target, Key=key, Body=spool, IfNoneMatch="*",
                               ServerSideEncryption="AES256", **meta)
                copied += 1
            restored = dst.get_object(Bucket=target, Key=key)
            if digest(restored["Body"]) != actual:
                raise ValueError("복원 파일 SHA-256 불일치")
    if inventory(src, origin) != before or set(inventory(dst, target)) != set(before):
        raise ValueError("검증 도중 목록 변경")
    return {"verified": len(before), "copied": copied}


if __name__ == "__main__":
    import boto3
    cli = argparse.ArgumentParser()
    cli.add_argument("--copy", action="store_true")
    args = cli.parse_args()
    endpoint = os.environ["SOURCE_ENDPOINT"]
    if not re.fullmatch(r"https://[a-f0-9]{32}\.r2\.cloudflarestorage\.com", endpoint):
        raise ValueError("원본 엔드포인트 확인 필요")
    source = boto3.client("s3", endpoint_url=endpoint, region_name=os.environ["SOURCE_REGION"],
                          aws_access_key_id=os.environ["SOURCE_KEY_ID"],
                          aws_secret_access_key=os.environ["SOURCE_SECRET"])
    target = boto3.client("s3", region_name="ap-northeast-2")
    bucket = os.environ["TARGET_BUCKET"]
    if not all(target.get_public_access_block(Bucket=bucket)["PublicAccessBlockConfiguration"].get(k)
               for k in ("BlockPublicAcls","IgnorePublicAcls","BlockPublicPolicy","RestrictPublicBuckets")):
        raise ValueError("퍼블릭 액세스 차단 확인 필요")
    print(transfer(source, target, os.environ["SOURCE_BUCKET"], bucket, args.copy))
