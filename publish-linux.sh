#!/bin/bash

# Linux build script for Doe Language
# Usage: ./publish-linux.sh [linux-x64|linux-arm64]

RUNTIME="${1:-linux-x64}"
CONFIGURATION="${2:-Release}"
PROJECT_PATH="Other_Bullshit/Doe-Language.csproj"
OUTPUT_PATH="published/${RUNTIME}"

echo "Building Doe Language for Linux..."
echo "Runtime: $RUNTIME"
echo "Configuration: $CONFIGURATION"
echo "Output: $OUTPUT_PATH"

# Ensure dotnet is installed
if ! command -v dotnet &> /dev/null; then
    echo "Error: dotnet CLI is not installed. Please install .NET SDK."
    exit 1
fi

# Create output directory
mkdir -p "$OUTPUT_PATH"

# Run dotnet publish
dotnet publish "$PROJECT_PATH" \
  -c "$CONFIGURATION" \
  -r "$RUNTIME" \
  --self-contained true \
  -p:PublishSingleFile=true \
  -p:PublishTrimmed=false \
  -o "$OUTPUT_PATH"

EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo ""
    echo "✓ Build successful!"
    echo "Binary location: $OUTPUT_PATH/dough"
    echo "To run: $OUTPUT_PATH/dough <file.doe>"
else
    echo "✗ Build failed with exit code $EXIT_CODE"
fi

exit $EXIT_CODE
