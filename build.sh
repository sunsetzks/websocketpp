#!/bin/bash

# WebSocket++ Build Script with vcpkg
# Supports building tests and examples with vcpkg dependencies

set -e  # Exit on any error

# Script configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$SCRIPT_DIR"
BUILD_DIR="$PROJECT_ROOT/build"
VCPKG_DIR="$PROJECT_ROOT/vcpkg"

# Default options
BUILD_TYPE="Release"
BUILD_EXAMPLES="ON"
BUILD_TESTS="ON"
CLEAN_BUILD="OFF"
VERBOSE="OFF"
CXX_STANDARD="11"
PARALLEL_JOBS="$(nproc)"
BOOTSTRAP_VCPKG="AUTO"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Print colored output
print_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Show help
show_help() {
    echo "WebSocket++ Build Script with vcpkg"
    echo ""
    echo "Usage: $0 [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -h, --help              Show this help message"
    echo "  -c, --clean             Clean build directory before building"
    echo "  -t, --build-type TYPE   Build type: Debug, Release, RelWithDebInfo (default: Release)"
    echo "  -e, --examples BOOL     Build examples: ON/OFF (default: ON)"
    echo "  -T, --tests BOOL        Build tests: ON/OFF (default: ON)"
    echo "  -s, --std VERSION       C++ standard version: 11, 14, 17, 20 (default: 11)"
    echo "  -j, --jobs NUM          Number of parallel jobs (default: $(nproc))"
    echo "  -v, --verbose           Verbose output"
    echo "  --bootstrap-vcpkg BOOL  Bootstrap vcpkg: AUTO/ON/OFF (default: AUTO)"
    echo "  --version-check         Check and display version information"
    echo ""
    echo "Examples:"
    echo "  $0                      # Build with default settings using vcpkg"
    echo "  $0 -c -t Debug          # Clean build in Debug mode"
    echo "  $0 -s 17                # Use C++17 standard"
    echo "  $0 -e OFF -T ON         # Build only tests, no examples"
    echo "  $0 --bootstrap-vcpkg ON # Force bootstrap vcpkg"
    echo "  $0 --version-check      # Show version information"
    echo ""
    echo "Note: This script uses vcpkg for dependency management."
    echo "All dependencies will be automatically downloaded and built via vcpkg."
    echo ""
}

# Check version information
check_versions() {
    print_info "Checking version information..."
    
    # Check if version_check exists, if not create it
    if [ ! -f "$PROJECT_ROOT/version_check" ]; then
        print_info "Building version checker..."
        cd "$PROJECT_ROOT"
        g++ -std=c++11 -I./websocketpp -I/usr/include version_check.cpp -o version_check -lboost_system -pthread 2>/dev/null || {
            print_warning "Could not build version checker"
            return 1
        }
    fi
    
    echo ""
    echo "=== System Information ==="
    echo "GCC Version: $(gcc --version | head -n1)"
    echo "CMake Version: $(cmake --version | head -n1)"
    echo ""
    
    if [ -f "$PROJECT_ROOT/version_check" ]; then
        "$PROJECT_ROOT/version_check"
    fi
    
    echo ""
    echo "=== Available Libraries ==="
    echo "Boost packages:"
    dpkg -l | grep libboost | head -5 | awk '{print "  " $2 " - " $3}'
    
    echo ""
    echo "Standalone ASIO:"
    if dpkg -l | grep -q libasio-dev; then
        echo "  libasio-dev - $(dpkg -l | grep libasio-dev | awk '{print $3}')"
    else
        echo "  Not installed (run: sudo apt install libasio-dev)"
    fi
    echo ""
}

# Parse command line arguments
parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -h|--help)
                show_help
                exit 0
                ;;
            -c|--clean)
                CLEAN_BUILD="ON"
                shift
                ;;
            -t|--build-type)
                BUILD_TYPE="$2"
                shift 2
                ;;
            -e|--examples)
                BUILD_EXAMPLES="$2"
                shift 2
                ;;
            -T|--tests)
                BUILD_TESTS="$2"
                shift 2
                ;;
            -s|--std)
                CXX_STANDARD="$2"
                shift 2
                ;;
            -j|--jobs)
                PARALLEL_JOBS="$2"
                shift 2
                ;;
            -v|--verbose)
                VERBOSE="ON"
                shift
                ;;
            --bootstrap-vcpkg)
                BOOTSTRAP_VCPKG="$2"
                shift 2
                ;;
            --version-check)
                check_versions
                exit 0
                ;;
            *)
                print_error "Unknown option: $1"
                show_help
                exit 1
                ;;
        esac
    done
}

# Validate arguments
validate_args() {
    case $BUILD_TYPE in
        Debug|Release|RelWithDebInfo|MinSizeRel)
            ;;
        *)
            print_error "Invalid build type: $BUILD_TYPE"
            exit 1
            ;;
    esac
    
    case $BUILD_EXAMPLES in
        ON|OFF)
            ;;
        *)
            print_error "Invalid examples option: $BUILD_EXAMPLES"
            exit 1
            ;;
    esac
    
    case $BUILD_TESTS in
        ON|OFF)
            ;;
        *)
            print_error "Invalid tests option: $BUILD_TESTS"
            exit 1
            ;;
    esac
    
    if ! [[ "$PARALLEL_JOBS" =~ ^[0-9]+$ ]] || [ "$PARALLEL_JOBS" -eq 0 ]; then
        print_error "Invalid number of jobs: $PARALLEL_JOBS"
        exit 1
    fi
}

# Check basic dependencies (tools, not libraries)
check_basic_dependencies() {
    print_info "Checking basic dependencies..."
    
    # Check CMake
    if ! command -v cmake >/dev/null 2>&1; then
        print_error "CMake is not installed. Install with: sudo apt install cmake"
        exit 1
    fi
    
    # Check minimum CMake version
    CMAKE_VERSION=$(cmake --version | head -n1 | cut -d' ' -f3)
    print_info "CMake version: $CMAKE_VERSION"
    
    # Check compiler
    if ! command -v g++ >/dev/null 2>&1; then
        print_error "g++ is not installed. Install with: sudo apt install build-essential"
        exit 1
    fi
    
    # Check GCC version
    GCC_VERSION=$(g++ --version | head -n1 | cut -d' ' -f4)
    print_info "GCC version: $GCC_VERSION"
    
    # Check git
    if ! command -v git >/dev/null 2>&1; then
        print_error "git is not installed. Install with: sudo apt install git"
        exit 1
    fi
    
    print_success "Basic dependencies found"
}

# Setup and check vcpkg
setup_vcpkg() {
    print_info "Setting up vcpkg..."
    
    # Check if vcpkg directory exists
    if [ ! -d "$VCPKG_DIR" ]; then
        print_error "vcpkg directory not found at $VCPKG_DIR"
        print_info "Please run: git clone https://github.com/Microsoft/vcpkg.git vcpkg"
        exit 1
    fi
    
    # Check if vcpkg is bootstrapped
    VCPKG_EXECUTABLE="$VCPKG_DIR/vcpkg"
    if [ ! -f "$VCPKG_EXECUTABLE" ]; then
        if [ "$BOOTSTRAP_VCPKG" = "OFF" ]; then
            print_error "vcpkg is not bootstrapped and auto-bootstrap is disabled"
            print_info "Please run: ./vcpkg/bootstrap-vcpkg.sh"
            exit 1
        else
            print_info "Bootstrapping vcpkg..."
            cd "$VCPKG_DIR"
            if ! ./bootstrap-vcpkg.sh; then
                print_error "Failed to bootstrap vcpkg"
                exit 1
            fi
            cd "$PROJECT_ROOT"
        fi
    fi
    
    # Check vcpkg.json exists
    if [ ! -f "$PROJECT_ROOT/vcpkg.json" ]; then
        print_error "vcpkg.json manifest file not found"
        exit 1
    fi
    
    print_success "vcpkg setup completed"
}

# Setup build directory
setup_build_dir() {
    if [ "$CLEAN_BUILD" = "ON" ] && [ -d "$BUILD_DIR" ]; then
        print_info "Cleaning build directory..."
        rm -rf "$BUILD_DIR"
    fi
    
    if [ ! -d "$BUILD_DIR" ]; then
        print_info "Creating build directory..."
        mkdir -p "$BUILD_DIR"
    fi
}

# Configure with CMake
configure_cmake() {
    print_info "Configuring CMake with vcpkg..."
    
    cd "$BUILD_DIR"
    
    # Prepare CMake arguments
    CMAKE_ARGS=(
        "-DCMAKE_BUILD_TYPE=$BUILD_TYPE"
        "-DBUILD_EXAMPLES=$BUILD_EXAMPLES"
        "-DBUILD_TESTS=$BUILD_TESTS"
        "-DCMAKE_CXX_STANDARD=$CXX_STANDARD"
        "-DENABLE_CPP11=ON"
        "-DCMAKE_TOOLCHAIN_FILE=$VCPKG_DIR/scripts/buildsystems/vcpkg.cmake"
    )
    
    # Add verbose flag if requested
    if [ "$VERBOSE" = "ON" ]; then
        CMAKE_ARGS+=("-DCMAKE_VERBOSE_MAKEFILE=ON")
    fi
    
    print_info "Using vcpkg toolchain: $VCPKG_DIR/scripts/buildsystems/vcpkg.cmake"
    print_info "CMake command: cmake ${CMAKE_ARGS[*]} .."
    
    if ! cmake "${CMAKE_ARGS[@]}" ..; then
        print_error "CMake configuration failed"
        print_info "Make sure vcpkg dependencies are available or will be built automatically"
        exit 1
    fi
    
    print_success "CMake configuration completed"
}

# Build the project
build_project() {
    print_info "Building project with $PARALLEL_JOBS parallel jobs..."
    
    cd "$BUILD_DIR"
    
    BUILD_ARGS=("--build" "." "--config" "$BUILD_TYPE" "--parallel" "$PARALLEL_JOBS")
    
    if [ "$VERBOSE" = "ON" ]; then
        BUILD_ARGS+=("--verbose")
    fi
    
    if ! cmake "${BUILD_ARGS[@]}"; then
        print_error "Build failed"
        exit 1
    fi
    
    print_success "Build completed successfully"
}

# Show build results
show_results() {
    print_info "Build results:"
    
    echo ""
    echo "=== Build Configuration ==="
    echo "Build Type: $BUILD_TYPE"
    echo "Examples: $BUILD_EXAMPLES"
    echo "Tests: $BUILD_TESTS"
    echo "Dependencies: vcpkg"
    echo "C++ Standard: C++$CXX_STANDARD"
    echo "Parallel Jobs: $PARALLEL_JOBS"
    echo "vcpkg Directory: $VCPKG_DIR"
    
    echo ""
    echo "=== Built Targets ==="
    
    if [ "$BUILD_EXAMPLES" = "ON" ] && [ -d "$BUILD_DIR/bin" ]; then
        echo "Examples (in build/bin/):"
        find "$BUILD_DIR/bin" -name "*" -executable -type f | sort | sed 's|.*/||' | sed 's/^/  /'
    fi
    
    if [ "$BUILD_TESTS" = "ON" ]; then
        echo "Tests:"
        find "$BUILD_DIR" -name "*test*" -executable -type f | sort | sed 's|.*/||' | sed 's/^/  /'
    fi
    
    echo ""
    echo "=== Usage ==="
    if [ "$BUILD_EXAMPLES" = "ON" ]; then
        echo "Run examples: ./build/bin/<example_name>"
        echo "Example: ./build/bin/echo_server"
    fi
    
    if [ "$BUILD_TESTS" = "ON" ]; then
        echo "Run tests: cd build && ctest"
    fi
    
    echo ""
    print_success "Build script completed successfully!"
}

# Main function
main() {
    echo "=== WebSocket++ Build Script with vcpkg ==="
    echo ""
    
    parse_args "$@"
    validate_args
    check_basic_dependencies
    setup_vcpkg
    setup_build_dir
    configure_cmake
    build_project
    show_results
}

# Run main function
main "$@"
