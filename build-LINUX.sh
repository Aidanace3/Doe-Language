#!/bin/bash

# Doe Language - Linux Release Build Script
# Builds the complete Doe Language runtime and packages for Linux
# Usage: ./build-LINUX.sh [version] [runtime]
# Example: ./build-LINUX.sh 1.0.0 linux-x64

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUNTIME="${2:-linux-x64}"
VERSION="${1:-1.0.0}"
CONFIGURATION="Release"

ARTIFACTS_ROOT="${SCRIPT_DIR}/artifacts/${VERSION}"
RUNTIME_OUT="${SCRIPT_DIR}/published/${RUNTIME}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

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

# FIX .NET FXR CORRUPTION FIRST
fix_fxr_corruption() {
    if [ -d "/usr/lib64/dotnet/host/fxr" ]; then
        FXR_CONTENTS=$(ls -A /usr/lib64/dotnet/host/fxr 2>/dev/null)
        if [ -z "$FXR_CONTENTS" ]; then
            print_error ".NET FXR directory is empty - corrupted installation detected"
            print_info "Repairing .NET installation..."
            
            # Clear corrupted cache
            print_debug "Clearing .NET cache..."
            rm -rf ~/.dotnet/x64/fxr 2>/dev/null || true
            rm -rf ~/.dotnet/shared 2>/dev/null || true
            
            # Set DOTNET_ROOT
            DOTNET_BIN=$(which dotnet)
            DOTNET_DIR=$(dirname "$DOTNET_BIN")
            DOTNET_ROOT="${DOTNET_DIR%/bin}"
            
            print_debug "Setting DOTNET_ROOT=${DOTNET_ROOT}"
            export DOTNET_ROOT="$DOTNET_ROOT"
            export DOTNET_ROOT_X64="$DOTNET_ROOT"
            export DOTNET_SKIP_FIRST_TIME_EXPERIENCE=true
            export DOTNET_CLI_TELEMETRY_OPTOUT=true
            
            print_success "Repair applied"
        fi
    fi
}

# Initialize git submodules
init_submodules() {
    print_header "Initializing Git Submodules"
    
    if [ ! -f "Dough/Doe-Language.csproj" ]; then
        print_info "Initializing submodules..."
        git submodule update --init --recursive || {
            print_error "Failed to initialize submodules"
            exit 1
        }
    fi
    
    if [ ! -f "Dough/Doe-Language.csproj" ]; then
        print_error "Project file not found after submodule init: Dough/Doe-Language.csproj"
        exit 1
    fi
    
    print_success "Submodules initialized"
}

# Check prerequisites
check_prerequisites() {
    print_header "Checking Prerequisites"
    
    # FIX CORRUPTION BEFORE CHECKING
    fix_fxr_corruption
    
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
    
    # Ensure environment is set
    export DOTNET_SKIP_FIRST_TIME_EXPERIENCE=true
    export DOTNET_CLI_TELEMETRY_OPTOUT=true
    
    print_debug "Starting dotnet publish..."
    
    if ! dotnet publish "Dough/Doe-Language.csproj" \
        -c "$CONFIGURATION" \
        -r "$RUNTIME" \
        --self-contained true \
        -p:PublishSingleFile=true \
        -p:PublishTrimmed=false \
        -p:DebugType=none \
        -p:DebugSymbols=false \
        -o "$RUNTIME_OUT"; then
        
        print_error "Runtime build failed"
        exit 1
    fi
    
    print_success "Runtime build completed"
}

# Verify build output
verify_build() {
    print_header "Verifying Build Output"
    
    if [ ! -f "$RUNTIME_OUT/dough" ]; then
        print_error "No executable found in output directory"
        echo "Contents of $RUNTIME_OUT:"
        ls -lah "$RUNTIME_OUT/" || true
        exit 1
    fi
    
    # Check binary is executable
    if [ ! -x "$RUNTIME_OUT/dough" ]; then
        chmod +x "$RUNTIME_OUT/dough"
        print_success "Made binary executable"
    fi
    
    # Get binary size
    BINARY_SIZE=$(du -h "$RUNTIME_OUT/dough" | cut -f1)
    print_success "Binary found: dough ($BINARY_SIZE)"
}

# Package runtime artifacts
package_runtime() {
    print_header "Packaging Runtime Artifacts"
    
    RUNTIME_ARTIFACT_DIR="${ARTIFACTS_ROOT}/runtime-${RUNTIME}"
    mkdir -p "$RUNTIME_ARTIFACT_DIR"
    
    # Copy all published files
    cp -r "${RUNTIME_OUT}"/* "$RUNTIME_ARTIFACT_DIR/" || {
        print_error "Failed to copy runtime files"
        exit 1
    }
    
    # Make binary executable
    chmod +x "${RUNTIME_ARTIFACT_DIR}/dough"
    print_success "Runtime packaged and binary made executable"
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
    
    cat > "$RELEASE_NOTES" << EOF
# Doe Language v${VERSION} - Linux Release

## Build Information
- **Version**: ${VERSION}
- **Runtime**: ${RUNTIME}
- **Build Date**: $(date -u +'%Y-%m-%d %H:%M:%S UTC')
- **.NET SDK**: $(dotnet --version)
- **Build Host**: $(uname -s) $(uname -r)

## Contents

### Runtime
- \`runtime-${RUNTIME}/\`: Complete self-contained runtime
  - \`dough\`: Main executable
  - All required dependencies included

## Installation

### Quick Start

1. Extract:
   \`\`\`bash
   tar -xzf dough-language-${VERSION}-${RUNTIME}.tar.gz
   cd runtime-${RUNTIME}
   \`\`\`

2. Run:
   \`\`\`bash
   ./dough examples/test.doe
   ./dough --version
   \`\`\`

### System-wide Installation

\`\`\`bash
sudo cp runtime-${RUNTIME}/dough /usr/local/bin/
dough <file.doe>
\`\`\`

## Supported Platforms
- Linux x86-64
- Linux ARM64 (if built with linux-arm64)
- Linux ARM (if built with linux-arm)

## Repository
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
    
    init_submodules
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
    echo "  1. Extract: tar -xzf ${ARTIFACTS_ROOT}/dough-language-${VERSION}-${RUNTIME}.tar.gz"
    echo "  2. Run:     ./runtime-${RUNTIME}/dough <file.doe>"
    echo ""
}

# Run main function
main
