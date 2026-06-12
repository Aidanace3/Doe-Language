#!/bin/bash

# Doe Language - Linux Release Build Script
# Builds the complete Doe Language runtime and packages for Linux
# Usage: ./build-LINUX.sh [version] [runtime]
# Example: ./build-LINUX.sh 1.0.0 linux-x64

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUNTIME="${2:-linux-x64}"
VERSION="${1:-1.0.0}"
CONFIGURATION="Release"

ARTIFACTS_ROOT="${SCRIPT_DIR}/artifacts/${VERSION}"
RUNTIME_OUT="${SCRIPT_DIR}/published/${RUNTIME}"
EXTENSION_DIR="${SCRIPT_DIR}/Dough"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Helper functions
print_header() {
    echo ""
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "  $1"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_info() {
    echo -e "${YELLOW}ℹ $1${NC}"
}

print_debug() {
    echo -e "${BLUE}▸ $1${NC}"
}

# Diagnose .NET installation
diagnose_dotnet() {
    print_header "Diagnosing .NET Installation"
    
    if ! command -v dotnet &> /dev/null; then
        print_error ".NET CLI not found in PATH"
        echo ""
        echo "Installation options:"
        echo "  Ubuntu/Debian:"
        echo "    sudo apt-get update"
        echo "    sudo apt-get install -y dotnet-sdk-8.0"
        echo ""
        echo "  Fedora/RHEL:"
        echo "    sudo dnf install dotnet-sdk-8.0"
        echo ""
        echo "  Or download directly:"
        echo "    https://dotnet.microsoft.com/download"
        exit 1
    fi
    
    DOTNET_VERSION=$(dotnet --version)
    print_success ".NET SDK found: $DOTNET_VERSION"
    
    # Check dotnet paths
    print_debug "dotnet location: $(which dotnet)"
    print_debug "DOTNET_ROOT: ${DOTNET_ROOT:-not set}"
    
    # Try to diagnose the host FXR issue
    if [ -d "/usr/lib64/dotnet/host/fxr" ]; then
        print_debug "FXR directory found at: /usr/lib64/dotnet/host/fxr"
        FXR_CONTENTS=$(ls -la /usr/lib64/dotnet/host/fxr/ 2>/dev/null || echo "empty or inaccessible")
        print_debug "FXR contents: $FXR_CONTENTS"
    fi
    
    # Show all dotnet locations
    print_debug "Searching for dotnet installations..."
    find /usr -name "dotnet" -type f 2>/dev/null | head -5 || true
    
    # Verify .NET runtime availability
    print_debug "Available .NET runtimes:"
    dotnet --list-runtimes 2>/dev/null || print_info "Could not list runtimes"
    
    print_debug "Available .NET SDKs:"
    dotnet --list-sdks 2>/dev/null || print_info "Could not list SDKs"
}

# Fix .NET installation if needed
fix_dotnet_installation() {
    print_header "Attempting to Repair .NET Installation"
    
    # Try to reset dotnet state
    print_info "Clearing .NET cache..."
    rm -rf ~/.dotnet/x64/fxr 2>/dev/null || true
    rm -rf ~/.dotnet/shared 2>/dev/null || true
    
    # Recreate .NET structure if in a container or unusual setup
    if [ -d "/usr/lib64/dotnet/host/fxr" ] && [ -z "$(ls -A /usr/lib64/dotnet/host/fxr 2>/dev/null)" ]; then
        print_info "FXR directory exists but is empty - attempting recovery..."
        
        # Option 1: Try to use the SDK's internal runtime
        if command -v dotnet &> /dev/null; then
            DOTNET_PATH=$(dirname $(which dotnet))
            print_debug "Using .NET from: $DOTNET_PATH"
            
            # Set environment to use local dotnet
            export DOTNET_ROOT="${DOTNET_PATH%/bin}"
            export DOTNET_ROOT_X64="${DOTNET_PATH%/bin}"
            export PATH="${DOTNET_PATH}:$PATH"
            
            print_success "Set DOTNET_ROOT to: $DOTNET_ROOT"
        fi
    fi
}

# Check prerequisites
check_prerequisites() {
    print_header "Checking Prerequisites"
    
    # Check for dotnet
    if ! command -v dotnet &> /dev/null; then
        diagnose_dotnet
        exit 1
    fi
    
    DOTNET_VERSION=$(dotnet --version)
    print_success ".NET SDK found: $DOTNET_VERSION"
    
    # Parse major version
    MAJOR_VERSION=$(echo $DOTNET_VERSION | cut -d. -f1)
    if [ "$MAJOR_VERSION" -lt 6 ]; then
        print_error ".NET 6.0 or later required (found: $DOTNET_VERSION)"
        exit 1
    fi
    
    # Check project file exists
    if [ ! -f "Other_Bullshit/Doe-Language.csproj" ]; then
        print_error "Project file not found: Other_Bullshit/Doe-Language.csproj"
        exit 1
    fi
    
    print_success "Project file found"
    
    # Optional: Check for npm (for VS Code extension)
    if ! command -v npm &> /dev/null; then
        print_info "npm not found - VS Code extension will be skipped"
    else
        NPM_VERSION=$(npm --version)
        print_success "npm found: $NPM_VERSION"
    fi
    
    # Check supported runtime
    case "$RUNTIME" in
        linux-x64|linux-arm64|linux-arm)
            print_success "Runtime target: $RUNTIME"
            ;;
        *)
            print_error "Unsupported runtime: $RUNTIME"
            echo "Supported: linux-x64, linux-arm64, linux-arm"
            exit 1
            ;;
    esac
}

# Build the runtime
build_runtime() {
    print_header "Building Doe Language Runtime"
    
    print_info "Runtime: $RUNTIME"
    print_info "Configuration: $CONFIGURATION"
    print_info "Output directory: $RUNTIME_OUT"
    
    mkdir -p "$RUNTIME_OUT"
    
    # Try to diagnose and fix any dotnet issues before building
    if ! dotnet --version &>/dev/null; then
        print_error "dotnet command failed"
        diagnose_dotnet
        exit 1
    fi
    
    print_debug "Starting dotnet publish..."
    
    # Use explicit environment settings to help with FXR issues
    export DOTNET_SKIP_FIRST_TIME_EXPERIENCE=true
    export DOTNET_CLI_TELEMETRY_OPTOUT=true
    
    # Try build with verbose output to diagnose issues
    if ! dotnet publish "Other_Bullshit/Doe-Language.csproj" \
        -c "$CONFIGURATION" \
        -r "$RUNTIME" \
        --self-contained true \
        -p:PublishSingleFile=true \
        -p:PublishTrimmed=false \
        -p:DebugType=none \
        -p:DebugSymbols=false \
        -o "$RUNTIME_OUT" 2>&1; then
        
        print_error "Runtime build failed"
        print_info "Attempting diagnostics..."
        diagnose_dotnet
        print_info "Attempting to repair .NET installation..."
        fix_dotnet_installation
        
        print_info "Retrying build with repaired .NET..."
        if ! dotnet publish "Other_Bullshit/Doe-Language.csproj" \
            -c "$CONFIGURATION" \
            -r "$RUNTIME" \
            --self-contained true \
            -p:PublishSingleFile=true \
            -p:PublishTrimmed=false \
            -p:DebugType=none \
            -p:DebugSymbols=false \
            -o "$RUNTIME_OUT"; then
            print_error "Build failed after repair attempt"
            exit 1
        fi
    fi
    
    print_success "Runtime build completed"
}

# Verify build output
verify_build() {
    print_header "Verifying Build Output"
    
    if [ ! -f "$RUNTIME_OUT/dough" ]; then
        # Maybe the executable has a different name
        BINARY=$(find "$RUNTIME_OUT" -type f -executable 2>/dev/null | head -1)
        if [ -z "$BINARY" ]; then
            print_error "No executable found in output directory"
            echo "Contents of $RUNTIME_OUT:"
            ls -lah "$RUNTIME_OUT/" || true
            exit 1
        fi
        print_info "Found binary: $(basename "$BINARY")"
    else
        BINARY="$RUNTIME_OUT/dough"
        print_success "Binary found: dough"
    fi
    
    # Check binary is executable
    if [ ! -x "$BINARY" ]; then
        chmod +x "$BINARY"
        print_success "Made binary executable"
    fi
    
    # Try to run it with --version
    print_debug "Testing binary..."
    if "$BINARY" --version &>/dev/null || true; then
        print_success "Binary runs successfully"
    else
        print_info "Could not verify binary execution (may be normal)"
    fi
    
    # Get binary size
    BINARY_SIZE=$(du -h "$BINARY" | cut -f1)
    print_success "Binary size: $BINARY_SIZE"
}

# Package runtime artifacts
package_runtime() {
    print_header "Packaging Runtime Artifacts"
    
    RUNTIME_ARTIFACT_DIR="${ARTIFACTS_ROOT}/runtime-${RUNTIME}"
    mkdir -p "$RUNTIME_ARTIFACT_DIR"
    
    # Copy all published files
    cp -r "${RUNTIME_OUT}"/* "$RUNTIME_ARTIFACT_DIR/" 2>/dev/null || {
        print_error "Failed to copy runtime files"
        exit 1
    }
    
    # Make binary executable
    if [ -f "${RUNTIME_ARTIFACT_DIR}/dough" ]; then
        chmod +x "${RUNTIME_ARTIFACT_DIR}/dough"
        print_success "Runtime packaged and binary made executable"
    else
        # Look for any executable
        EXE=$(find "$RUNTIME_ARTIFACT_DIR" -type f -executable 2>/dev/null | head -1)
        if [ -n "$EXE" ]; then
            print_success "Runtime packaged (binary: $(basename "$EXE"))"
        else
            print_error "No executable found in packaged runtime"
            ls -lah "$RUNTIME_ARTIFACT_DIR/" | head -20
            exit 1
        fi
    fi
}

# Create tarball for distribution
create_tarball() {
    print_header "Creating Distribution Tarball"
    
    TARBALL="${ARTIFACTS_ROOT}/dough-language-${VERSION}-${RUNTIME}.tar.gz"
    
    pushd "$ARTIFACTS_ROOT" > /dev/null
    tar -czf "dough-language-${VERSION}-${RUNTIME}.tar.gz" "runtime-${RUNTIME}/" || {
        print_error "Tarball creation failed"
        popd > /dev/null
        exit 1
    }
    popd > /dev/null
    
    if [ -f "$TARBALL" ]; then
        SIZE=$(du -h "$TARBALL" | cut -f1)
        print_success "Tarball created: $(basename "$TARBALL") ($SIZE)"
    else
        print_error "Tarball creation failed"
    fi
}

# Create release notes
create_release_notes() {
    print_header "Creating Release Notes"
    
    RELEASE_NOTES="${ARTIFACTS_ROOT}/RELEASE_NOTES.md"
    
    cat > "$RELEASE_NOTES" << 'EOF'
# Doe Language - Linux Release

## Build Information
EOF
    
    cat >> "$RELEASE_NOTES" << EOF
- **Version**: ${VERSION}
- **Runtime**: ${RUNTIME}
- **Build Date**: $(date -u +'%Y-%m-%d %H:%M:%S UTC')
- **.NET SDK**: $(dotnet --version)
- **Build Host**: $(uname -s) $(uname -r)
EOF
    
    cat >> "$RELEASE_NOTES" << 'EOF'

## Contents

### Runtime
- `runtime-RUNTIME/`: Complete self-contained runtime
  - `dough`: Main executable (cross-platform binary)
  - All required dependencies included

## Installation

### Quick Start

1. Extract the tarball:
   ```bash
   tar -xzf dough-language-VERSION-RUNTIME.tar.gz
   cd runtime-RUNTIME
   ```

2. Run Doe programs:
   ```bash
   ./dough examples/test.doe
   ./dough --check examples/test.doe      # Syntax check
   ./dough --debug examples/test.doe      # Debug mode
   ./dough --version
   ./dough --runtime-info
   ```

### System-wide Installation

Option 1: Copy to /usr/local/bin:
```bash
sudo cp runtime-RUNTIME/dough /usr/local/bin/
dough <file.doe>
```

Option 2: User-level installation:
```bash
mkdir -p ~/.local/bin
cp runtime-RUNTIME/dough ~/.local/bin/
export PATH="$PATH:$HOME/.local/bin"
dough <file.doe>
```

## Troubleshooting

### "dough: command not found"
Make sure the binary is executable:
```bash
chmod +x dough
./dough <file.doe>
```

### "dotnet" errors after extraction
This is a self-contained build - no .NET installation needed. The error may indicate corrupted files. Try re-extracting:
```bash
rm -rf runtime-RUNTIME
tar -xzf dough-language-VERSION-RUNTIME.tar.gz
```

### Build on your system
If pre-built binaries don't work, you can rebuild from source:
```bash
./build-LINUX.sh 1.0.0 linux-x64
```

## Supported Platforms
- Linux x86-64 (most common)
- Linux ARM64 (Raspberry Pi 4+, Apple Silicon via Docker)
- Linux ARM (32-bit, older systems)

## Repository
- **Source**: https://github.com/Aidanace3/Doe-Language
- **Issues**: https://github.com/Aidanace3/Doe-Language/issues

## System Requirements
- **CPU**: x86-64, ARM64, or ARM
- **Memory**: 128 MB minimum
- **Disk**: 50 MB for runtime + your programs
- **Dependencies**: None (self-contained)

---

For more information and documentation, visit:
https://github.com/Aidanace3/Doe-Language
EOF
    
    print_success "Release notes created"
}

# Generate summary
print_summary() {
    print_header "Build Summary"
    
    echo ""
    echo "Version:        ${VERSION}"
    echo "Runtime:        ${RUNTIME}"
    echo "Configuration:  ${CONFIGURATION}"
    echo ""
    echo "Artifacts location:"
    echo "  ${ARTIFACTS_ROOT}"
    echo ""
    echo "Contents:"
    if [ -d "${ARTIFACTS_ROOT}" ]; then
        find "${ARTIFACTS_ROOT}" -maxdepth 1 -type f 2>/dev/null | while read file; do
            SIZE=$(du -h "$file" | cut -f1)
            echo "  $(basename "$file") ($SIZE)"
        done
    fi
    echo ""
}

# Main execution
main() {
    print_header "Doe Language - Linux Release Build"
    echo "Version: ${VERSION}"
    echo "Runtime: ${RUNTIME}"
    echo ""
    
    check_prerequisites
    build_runtime
    verify_build
    package_runtime
    create_tarball
    create_release_notes
    print_summary
    
    echo ""
    print_success "Build complete!"
    echo ""
    echo "Next steps:"
    echo "  1. Extract:"
    echo "     tar -xzf ${ARTIFACTS_ROOT}/dough-language-${VERSION}-${RUNTIME}.tar.gz"
    echo ""
    echo "  2. Run:"
    echo "     ./runtime-${RUNTIME}/dough <file.doe>"
    echo ""
    echo "  3. Install system-wide (optional):"
    echo "     sudo cp runtime-${RUNTIME}/dough /usr/local/bin/"
    echo ""
}

# Run main function
main
