#!/bin/bash

# Linux build script for Doe Language
# Usage: ./publish-linux.sh [linux-x64|linux-arm64]

set -e

RUNTIME="${1:-linux-x64}"
CONFIGURATION="${2:-Release}"
PROJECT_PATH="Other_Bullshit/Doe-Language.csproj"
OUTPUT_PATH="published/${RUNTIME}"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_info() {
    echo -e "${YELLOW}ℹ $1${NC}"
}

print_debug() {
    echo -e "${BLUE}▸ $1${NC}"
}

echo "Building Doe Language for Linux..."
echo "Runtime: $RUNTIME"
echo "Configuration: $CONFIGURATION"
echo "Output: $OUTPUT_PATH"

# Ensure dotnet is installed
if ! command -v dotnet &> /dev/null; then
    print_error "dotnet CLI is not installed. Please install .NET SDK."
    echo ""
    echo "Installation options:"
    echo "  Ubuntu/Debian: sudo apt-get install -y dotnet-sdk-8.0"
    echo "  Fedora/RHEL:   sudo dnf install dotnet-sdk-8.0"
    echo "  Download:      https://dotnet.microsoft.com/download"
    exit 1
fi

DOTNET_VERSION=$(dotnet --version)
print_success "Found .NET SDK: $DOTNET_VERSION"

# Check for the known FXR issue
print_info "Checking .NET FXR installation..."
if [ -d "/usr/lib64/dotnet/host/fxr" ]; then
    FXR_CONTENTS=$(ls -A /usr/lib64/dotnet/host/fxr 2>/dev/null)
    if [ -z "$FXR_CONTENTS" ]; then
        print_error ".NET FXR directory is empty - corrupted installation detected"
        print_info "Attempting to repair..."
        
        # Clear corrupted cache
        print_debug "Clearing .NET cache..."
        rm -rf ~/.dotnet/x64/fxr 2>/dev/null || true
        rm -rf ~/.dotnet/shared 2>/dev/null || true
        
        # Set DOTNET_ROOT to help dotnet find itself
        DOTNET_BIN=$(which dotnet)
        DOTNET_DIR=$(dirname "$DOTNET_BIN")
        DOTNET_ROOT="${DOTNET_DIR%/bin}"
        
        print_debug "Setting DOTNET_ROOT=$DOTNET_ROOT"
        export DOTNET_ROOT="$DOTNET_ROOT"
        export DOTNET_ROOT_X64="$DOTNET_ROOT"
        export DOTNET_SKIP_FIRST_TIME_EXPERIENCE=true
        export DOTNET_CLI_TELEMETRY_OPTOUT=true
        
        print_success "Environment configured"
    fi
fi

# Create output directory
mkdir -p "$OUTPUT_PATH"

echo ""
print_info "Starting build..."
echo ""

# Run dotnet publish with repair settings
export DOTNET_SKIP_FIRST_TIME_EXPERIENCE=true
export DOTNET_CLI_TELEMETRY_OPTOUT=true

if dotnet publish "$PROJECT_PATH" \
  -c "$CONFIGURATION" \
  -r "$RUNTIME" \
  --self-contained true \
  -p:PublishSingleFile=true \
  -p:PublishTrimmed=false \
  -p:DebugType=none \
  -p:DebugSymbols=false \
  -o "$OUTPUT_PATH"; then
    
    echo ""
    print_success "Build successful!"
    
    # Verify binary exists and is executable
    if [ -f "$OUTPUT_PATH/dough" ]; then
        chmod +x "$OUTPUT_PATH/dough"
        print_success "Binary location: $OUTPUT_PATH/dough"
        
        # Get binary size
        SIZE=$(du -h "$OUTPUT_PATH/dough" | cut -f1)
        print_success "Binary size: $SIZE"
        
        echo ""
        echo "To run: $OUTPUT_PATH/dough <file.doe>"
        exit 0
    else
        print_error "Binary not found at $OUTPUT_PATH/dough"
        print_debug "Contents of $OUTPUT_PATH:"
        ls -lah "$OUTPUT_PATH/" || true
        exit 1
    fi
else
    EXIT_CODE=$?
    echo ""
    print_error "Build failed with exit code $EXIT_CODE"
    
    # Provide diagnostics
    print_info "Diagnostics:"
    echo "  dotnet version: $(dotnet --version)"
    echo "  dotnet location: $(which dotnet)"
    
    # Try to show the issue
    print_debug "Attempting to diagnose..."
    echo "  Available SDKs:"
    dotnet --list-sdks 2>/dev/null | sed 's/^/    /'
    echo "  Available runtimes:"
    dotnet --list-runtimes 2>/dev/null | sed 's/^/    /'
    
    exit $EXIT_CODE
fi
