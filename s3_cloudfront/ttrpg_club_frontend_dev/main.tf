# Dev counterpart to ../ttrpg_club_frontend — same shape, separate bucket/distribution
# so a dev frontend build (and the dev poll bot's Mini App pages) never touch the real
# site's bucket/cache.

resource "aws_s3_bucket" "frontend" {
  bucket = "ttrpg-club-frontend-dev"

  tags = {
    Terraform = "true"
    Project   = "ttrpg-club"
  }
}

resource "aws_s3_bucket_public_access_block" "frontend" {
  bucket                  = aws_s3_bucket.frontend.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_cloudfront_origin_access_control" "frontend" {
  name                              = "ttrpg-club-frontend-dev"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# Viewer-request routing, shared with prod (../frontend_router.js): trailing-slash 301s,
# 410 for old .php pages, and each page URL served from its prerendered copy under _pre/
# — so dev shows exactly what prod will before a release.
resource "aws_cloudfront_function" "router" {
  name    = "ttrpg-club-frontend-router-dev"
  runtime = "cloudfront-js-1.0"
  comment = "Canonical redirects, 410 for old .php, prerendered pages (dev)"
  publish = true
  code    = file("${path.module}/../frontend_router.js")
}

# HSTS: browsers that have visited once go straight to https for a year, skipping the
# http -> https redirect (subdomains too — www and dev are HTTPS-only already). Plus
# nosniff and a referrer policy that doesn't leak full URLs to other sites.
resource "aws_cloudfront_response_headers_policy" "security" {
  name    = "ttrpg-club-frontend-security-dev"
  comment = "HSTS and basic security headers for the club site (dev)"

  security_headers_config {
    strict_transport_security {
      access_control_max_age_sec = 31536000
      include_subdomains         = true
      preload                    = false
      override                   = true
    }
    content_type_options {
      override = true
    }
    referrer_policy {
      referrer_policy = "strict-origin-when-cross-origin"
      override        = true
    }
  }
}

resource "aws_cloudfront_distribution" "frontend" {
  enabled             = true
  default_root_object = "index.html"
  price_class         = "PriceClass_100"
  comment             = "TTRPG club website — static frontend (dev)"
  aliases             = ["dev.dnaclub.com.ua"]

  origin {
    domain_name              = aws_s3_bucket.frontend.bucket_regional_domain_name
    origin_id                = "s3-frontend"
    origin_access_control_id = aws_cloudfront_origin_access_control.frontend.id
  }

  default_cache_behavior {
    allowed_methods            = ["GET", "HEAD"]
    cached_methods             = ["GET", "HEAD"]
    target_origin_id           = "s3-frontend"
    viewer_protocol_policy     = "redirect-to-https"
    compress                   = true
    response_headers_policy_id = aws_cloudfront_response_headers_policy.security.id

    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.router.arn
    }

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }
  }

  # SPA client-side routing: any path CloudFront can't find in the bucket falls back
  # to index.html so React Router can handle it.
  custom_error_response {
    error_code         = 403
    response_code      = 200
    response_page_path = "/index.html"
  }
  custom_error_response {
    error_code         = 404
    response_code      = 200
    response_page_path = "/index.html"
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    acm_certificate_arn      = data.terraform_remote_state.dns.outputs.dev_certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }

  tags = {
    Terraform = "true"
    Project   = "ttrpg-club"
  }
}

data "aws_iam_policy_document" "frontend_bucket_policy" {
  statement {
    sid    = "AllowCloudFrontOAC"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.frontend.arn}/*"]

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.frontend.arn]
    }
  }
}

resource "aws_s3_bucket_policy" "frontend" {
  bucket = aws_s3_bucket.frontend.id
  policy = data.aws_iam_policy_document.frontend_bucket_policy.json
}
