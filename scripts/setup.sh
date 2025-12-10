#!/bin/bash

# =============================================================================
# Ollama + GuideLLM Helm Chart Deployment Script
# =============================================================================
# This script sets up a KIND cluster and deploys the Ollama + GuideLLM system
# =============================================================================

set -e  # Exit on error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Configuration
CLUSTER_NAME="ollama-guidellm-cluster"
NAMESPACE="llm-system"
RELEASE_NAME="ollama-guidellm"
CHART_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/ollama-guidellm-chart"
KIND_CONFIG="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/kind-config.yaml"
VALUES_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/config-production.yaml"

# =============================================================================
# Helper Functions
# =============================================================================

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

check_prerequisites() {
    log_info "Checking prerequisites..."
    
    local missing=0
    
    # Check for kind
    if ! command -v kind &> /dev/null; then
        log_warn "KIND is not installed."
        missing=1
    fi
    
    # Check for kubectl
    if ! command -v kubectl &> /dev/null; then
        log_warn "kubectl is not installed."
        missing=1
    fi
    
    # Check for helm
    if ! command -v helm &> /dev/null; then
        log_warn "Helm is not installed."
        missing=1
    fi
    
    # Check for podman
    if ! command -v podman &> /dev/null; then
        log_warn "Podman is not installed."
        missing=1
    fi
    
    if [ $missing -eq 1 ]; then
        log_error "Some prerequisites are missing."
        log_info "Run '$0 install-tools' to install them automatically (macOS only)"
        exit 1
    fi
    
    log_info "All prerequisites are installed."
}

install_prerequisites() {
    log_info "Installing prerequisites (macOS with Homebrew)..."
    
    # Check if Homebrew is installed
    if ! command -v brew &> /dev/null; then
        log_error "Homebrew is not installed. Please install it first:"
        log_info "https://brew.sh"
        exit 1
    fi
    
    # Install kubectl
    if ! command -v kubectl &> /dev/null; then
        log_info "Installing kubectl..."
        brew install kubectl
    else
        log_info "kubectl already installed: $(kubectl version --client --short 2>/dev/null || kubectl version --client 2>/dev/null | head -1)"
    fi
    
    # Install KIND
    if ! command -v kind &> /dev/null; then
        log_info "Installing KIND..."
        brew install kind
    else
        log_info "KIND already installed: $(kind --version)"
    fi
    
    # Install Helm
    if ! command -v helm &> /dev/null; then
        log_info "Installing Helm..."
        brew install helm
    else
        log_info "Helm already installed: $(helm version --short)"
    fi
    
    # Install Podman
    if ! command -v podman &> /dev/null; then
        log_info "Installing Podman..."
        brew install podman
    else
        log_info "Podman already installed: $(podman --version)"
    fi
    
    log_info "All prerequisites installed successfully!"
    log_info "Next steps:"
    log_info "  1. Run: $0 init-podman"
    log_info "  2. Run: $0 setup"
}

init_podman() {
    log_info "Initializing Podman machine..."
    
    # Check if machine already exists
    if podman machine list 2>/dev/null | grep -q "podman-machine-default"; then
        log_info "Podman machine already exists."
        
        # Check if it's running
        if podman machine list 2>/dev/null | grep "podman-machine-default" | grep -q "Running"; then
            log_info "Podman machine is already running."
            return 0
        else
            log_info "Starting existing Podman machine..."
            podman machine start
        fi
    else
        log_info "Creating new Podman machine..."
        podman machine init
        log_info "Starting Podman machine..."
        podman machine start
    fi
    
    # Verify Podman is working
    log_info "Verifying Podman..."
    if podman info &> /dev/null; then
        log_info "Podman is ready!"
    else
        log_error "Podman verification failed. Please check the output above."
        exit 1
    fi
}

# =============================================================================
# Cluster Management
# =============================================================================

create_cluster() {
    log_info "Creating KIND cluster: ${CLUSTER_NAME}..."
    
    # Ensure Podman is running
    if ! podman info &> /dev/null; then
        log_error "Podman is not running. Please run: $0 init-podman"
        exit 1
    fi
    
    # Check if cluster already exists
    if kind get clusters 2>/dev/null | grep -q "^${CLUSTER_NAME}$"; then
        log_warn "Cluster '${CLUSTER_NAME}' already exists."
        read -p "Do you want to delete and recreate it? (y/n) " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            log_info "Deleting existing cluster..."
            kind delete cluster --name "${CLUSTER_NAME}"
        else
            log_info "Using existing cluster."
            return 0
        fi
    fi
    
    # Create the cluster
    kind create cluster --config "${KIND_CONFIG}"
    
    log_info "Cluster created successfully."
    
    # Wait for cluster to be ready
    log_info "Waiting for cluster to be ready..."
    kubectl wait --for=condition=Ready nodes --all --timeout=120s
}

delete_cluster() {
    log_info "Deleting KIND cluster: ${CLUSTER_NAME}..."
    kind delete cluster --name "${CLUSTER_NAME}"
    log_info "Cluster deleted."
}

# =============================================================================
# Helm Repository Management
# =============================================================================

setup_helm_repos() {
    log_info "Setting up Helm repositories..."
    
    # Add Ollama Helm repository
    helm repo add ollama-helm https://otwld.github.io/ollama-helm/ || true
    
    # Update repositories
    helm repo update
    
    log_info "Helm repositories configured."
}

# =============================================================================
# Chart Deployment
# =============================================================================

update_dependencies() {
    log_info "Updating Helm chart dependencies..."
    
    cd "${CHART_DIR}"
    helm dependency update
    helm dependency build
    cd ..
    
    log_info "Dependencies updated and built."
}

deploy_chart() {
    log_info "Deploying Ollama + GuideLLM chart..."
    
    # Create namespace if it doesn't exist
    kubectl create namespace "${NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -
    
    # Install or upgrade the chart
    helm upgrade --install "${RELEASE_NAME}" "${CHART_DIR}" \
        --namespace "${NAMESPACE}" \
        --wait \
        --timeout 10m
    
    log_info "Chart deployed successfully."
}

uninstall_chart() {
    log_info "Uninstalling chart..."
    helm uninstall "${RELEASE_NAME}" --namespace "${NAMESPACE}" || true
    log_info "Chart uninstalled."
}

# =============================================================================
# Verification
# =============================================================================

verify_deployment() {
    log_info "Verifying deployment..."
    
    echo ""
    log_info "Pod Status:"
    kubectl get pods -n "${NAMESPACE}"
    
    echo ""
    log_info "Services:"
    kubectl get svc -n "${NAMESPACE}"
    
    echo ""
    log_info "Waiting for all pods to be ready..."
    kubectl wait --for=condition=Ready pods --all -n "${NAMESPACE}" --timeout=300s || {
        log_warn "Some pods may not be ready yet. Check status with: kubectl get pods -n ${NAMESPACE}"
    }
}

connectivity_test() {
    log_info "Testing connectivity from GuideLLM to Ollama..."
    
    # Get the GuideLLM pod name
    GUIDELLM_POD=$(kubectl get pods -n "${NAMESPACE}" -l app.kubernetes.io/name=guidellm -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
    
    if [ -z "${GUIDELLM_POD}" ]; then
        log_error "GuideLLM pod not found."
        return 1
    fi
    
    log_info "Testing connection to Ollama service..."
    kubectl exec -n "${NAMESPACE}" "${GUIDELLM_POD}" -- curl -s "http://${RELEASE_NAME}-ollama:11434/api/tags" || {
        log_warn "Connection test failed. Ollama might still be starting up."
    }
}

# =============================================================================
# Main Script
# =============================================================================

usage() {
    echo "Usage: $0 [command]"
    echo ""
    echo "Commands:"
    echo "  install-tools  - Install prerequisites (kubectl, kind, helm, podman) via Homebrew"
    echo "  init-podman    - Initialize and start Podman machine"
    echo "  setup          - Full setup: create cluster, deploy chart"
    echo "  cluster        - Create KIND cluster only"
    echo "  deploy         - Deploy the Helm chart only"
    echo "  verify         - Verify the deployment"
    echo "  test           - Run connectivity test"
    echo "  teardown       - Remove chart and delete cluster"
    echo "  help           - Show this help message"
    echo ""
    echo "First time setup (on a fresh machine):"
    echo "  1. $0 install-tools"
    echo "  2. $0 init-podman"
    echo "  3. $0 setup"
    echo ""
}

case "${1:-setup}" in
    install-tools)
        install_prerequisites
        ;;
    init-podman)
        init_podman
        ;;
    setup)
        check_prerequisites
        create_cluster
        setup_helm_repos
        update_dependencies
        deploy_chart
        verify_deployment
        echo ""
        log_info "Setup complete! Run '$0 test' to verify connectivity."
        ;;
    cluster)
        check_prerequisites
        create_cluster
        ;;
    deploy)
        check_prerequisites
        setup_helm_repos
        update_dependencies
        deploy_chart
        verify_deployment
        ;;
    verify)
        verify_deployment
        ;;
    test)
        connectivity_test
        ;;
    teardown)
        uninstall_chart
        delete_cluster
        ;;
    help|--help|-h)
        usage
        ;;
    *)
        log_error "Unknown command: $1"
        usage
        exit 1
        ;;
esac

