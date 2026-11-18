package main

import rego.v1

test_untagged_bucket_is_denied if {
	r := deny with input as {"resource_changes": [{
		"address": "aws_s3_bucket.x",
		"type": "aws_s3_bucket",
		"change": {"actions": ["create"], "after": {"tags": {"app": "brewbase"}}},
	}]}
	count(r) == 1
}

test_tagged_bucket_is_allowed if {
	r := deny with input as {"resource_changes": [{
		"address": "aws_s3_bucket.x",
		"type": "aws_s3_bucket",
		"change": {"actions": ["create"], "after": {"tags": {"cost-centre": "cc-1"}}},
	}]}
	count(r) == 0
}

test_null_tags_are_denied if {
	r := deny with input as {"resource_changes": [{
		"address": "aws_ebs_volume.v",
		"type": "aws_ebs_volume",
		"change": {"actions": ["create"], "after": {"tags": null}},
	}]}
	count(r) == 1
}
