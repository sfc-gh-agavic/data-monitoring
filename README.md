# Snowflake Data Monitoring & Governance

A production-ready demonstration of Snowflake's data quality monitoring, governance, and AI classification features using a medallion architecture.

## What It Does

Builds a complete data pipeline with automated quality checks, sensitive data detection, and AI-powered classification:

- **Bronze → Silver → Gold** pipeline with dynamic tables
- **Data Quality Monitoring** with custom DMFs and anomaly detection
- **PII Detection** with automatic classification and masking policies
- **AI Classification** for customer segmentation (government/student detection)

## Quick Start

Run scripts in order:

```bash
# 1. Set up pipeline (Bronze/Silver/Gold layers)
part1-pipeline-setup.sql

# 2. Configure data quality monitoring & DMFs
part2-data-quality-monitoring.sql

# 3. Apply data governance & classification
part3-data-governance-classification.sql

# 4. Add AI-powered classification
part4-ai-classification.sql

# 5. Clean up resources
part5-cleanup.sql
```

## Features

### Data Quality
- Custom Data Metric Functions (DMFs) for validation
- Anomaly detection on row count & freshness
- Referential integrity checks
- Volume consistency across layers
- Email notifications on failures

### Governance
- Automated PII detection using classification profiles
- Custom classifiers for domain-specific identifiers
- Tag-based masking policies
- Role-based access control

### AI Classification
- `AI_CLASSIFY()` for customer segmentation
- Government organization detection
- Student identification
- Context-aware classification using email/company data

## Data

`clickstream-data.csv` - Sample customer and order clickstream data

## Requirements

- Snowflake account with ACCOUNTADMIN access
- Email configured for notifications
- S3 integration (update credentials in part1)

