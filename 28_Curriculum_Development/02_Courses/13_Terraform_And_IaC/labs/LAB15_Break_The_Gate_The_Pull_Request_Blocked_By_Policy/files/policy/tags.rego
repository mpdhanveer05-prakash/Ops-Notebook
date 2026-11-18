package main

import rego.v1

# Every taggable resource created or updated by the plan must carry a cost-centre tag.
taggable := {"aws_s3_bucket", "aws_security_group", "aws_ebs_volume", "aws_kms_key"}

deny contains msg if {
	some rc in input.resource_changes
	rc.type in taggable
	not rc.change.actions == ["delete"]
	not rc.change.after.tags["cost-centre"]
	msg := sprintf("%s must have a cost-centre tag", [rc.address])
}
