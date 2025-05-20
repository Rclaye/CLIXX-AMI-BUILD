resource "aws_inspector_resource_group" "stack_res" {
  tags = {
    Name = "Test_Instance"
    Env  = "dev"
  }
  depends_on = [aws_instance.application_server]
}

resource "aws_inspector_assessment_target" "assessment" {
  name               = "Hardening Assessment"
  resource_group_arn = aws_inspector_resource_group.stack_res.arn
}

resource "aws_inspector_assessment_template" "stack_hardening_rules" {
  name       = "stack_rules"
  target_arn = aws_inspector_assessment_target.assessment.arn
  duration   = 3600
  
  rules_package_arns = [
  "arn:aws:inspector:us-east-2:646659390643:rulespackage/0-JnA8Zp85",
  "arn:aws:inspector:us-east-2:646659390643:rulespackage/0-m8r61nnh", 
  "arn:aws:inspector:us-east-2:646659390643:rulespackage/0-cE4kTR30", 
  "arn:aws:inspector:us-east-2:646659390643:rulespackage/0-AxKmMHPX", 
]
}

output "assessment_template_arn" {
    value=aws_inspector_assessment_template.stack_hardening_rules.arn
}