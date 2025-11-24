#!/usr/bin/env bash
set -e

# Detect script directory
BASE_DIR="$(cd "$(dirname "$0")" && pwd)"

# Output directory
mkdir -p "$BASE_DIR/../lambda_deploy"

# --- Scanner ---
cd "$BASE_DIR/scanner"
pip3 install -r requirements.txt -t package
cp handler.py package/
cd package
zip -r "$BASE_DIR/../lambda_deploy/finops-scanner.zip" .
cd "$BASE_DIR"

# --- Cleaner ---
cd "$BASE_DIR/cleaner"
pip3 install -r requirements.txt -t package
cp handler.py package/
cd package
zip -r "$BASE_DIR/../lambda_deploy/finops-cleaner.zip" .
cd "$BASE_DIR"

echo "📦 Packaging completed!"
