#!/bin/bash

# =============================================================================
# GuideLLM Benchmark Runner
# =============================================================================
# Simple script to run benchmarks from GuideLLM pod to Ollama pod
# =============================================================================

set -e

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

# Configuration
NAMESPACE="llm-system"
SERVICE_NAME="ollama-guidellm"
MODEL="tinyllama"

# Get GuideLLM pod
log_info "Finding GuideLLM pod..."
GUIDELLM_POD=$(kubectl get pods -n ${NAMESPACE} \
  -l app.kubernetes.io/name=guidellm \
  -o jsonpath='{.items[0].metadata.name}')

if [ -z "$GUIDELLM_POD" ]; then
    log_warn "GuideLLM pod not found!"
    exit 1
fi

log_info "Using pod: ${GUIDELLM_POD}"
log_info "Target service: ${SERVICE_NAME}:11434"
echo ""

# Ensure guidellm is installed
log_info "Checking if guidellm is installed..."
if ! kubectl exec -n ${NAMESPACE} ${GUIDELLM_POD} -- which guidellm &>/dev/null; then
    log_info "Installing guidellm..."
    kubectl exec -n ${NAMESPACE} ${GUIDELLM_POD} -- pip install guidellm --quiet
    log_info "GuideLLM installed successfully!"
fi

# Verify guidellm version
VERSION=$(kubectl exec -n ${NAMESPACE} ${GUIDELLM_POD} -- python3 -m guidellm --version 2>&1)
log_info "GuideLLM ${VERSION}"
echo ""

# Run benchmark based on argument
BENCHMARK_TYPE="${1:-quick}"

case "${BENCHMARK_TYPE}" in
    quick)
        log_info "Running quick benchmark (30 seconds)..."
        echo ""
        kubectl exec -n ${NAMESPACE} ${GUIDELLM_POD} -- python3 -m guidellm benchmark run \
          --target "http://${SERVICE_NAME}:11434/v1" \
          --model "${MODEL}" \
          --backend openai_http \
          --backend-kwargs '{"validate_backend": false}' \
          --data '{"prompt_tokens": 10, "output_tokens": 10}' \
          --processor gpt2 \
          --profile constant \
          --rate 0.3 \
          --max-seconds 30
        ;;
    
    medium)
        log_info "Running medium benchmark (60 seconds, higher load)..."
        echo ""
        kubectl exec -n ${NAMESPACE} ${GUIDELLM_POD} -- python3 -m guidellm benchmark run \
          --target "http://${SERVICE_NAME}:11434/v1" \
          --model "${MODEL}" \
          --backend openai_http \
          --backend-kwargs '{"validate_backend": false}' \
          --data '{"prompt_tokens": 20, "output_tokens": 30}' \
          --processor gpt2 \
          --profile constant \
          --rate 0.5 \
          --max-seconds 60
        ;;
    
    stress)
        log_info "Running stress test (concurrent requests)..."
        echo ""
        kubectl exec -n ${NAMESPACE} ${GUIDELLM_POD} -- python3 -m guidellm benchmark run \
          --target "http://${SERVICE_NAME}:11434/v1" \
          --model "${MODEL}" \
          --backend openai_http \
          --backend-kwargs '{"validate_backend": false}' \
          --data '{"prompt_tokens": 10, "output_tokens": 10}' \
          --processor gpt2 \
          --profile concurrent \
          --rate 3 \
          --max-seconds 30
        ;;
    
    custom)
        log_info "Running custom benchmark (interactive)..."
        echo ""
        log_info "Exec into pod for manual testing:"
        echo ""
        echo "  kubectl exec -it -n ${NAMESPACE} ${GUIDELLM_POD} -- bash"
        echo ""
        echo "Then run:"
        echo "  python3 -m guidellm benchmark run \\"
        echo "    --target http://${SERVICE_NAME}:11434/v1 \\"
        echo "    --model ${MODEL} \\"
        echo "    --backend openai_http \\"
        echo "    --data '{\"prompt_tokens\": 10, \"output_tokens\": 10}' \\"
        echo "    --profile constant \\"
        echo "    --rate 0.3 \\"
        echo "    --max-seconds 30"
        ;;
    
    *)
        echo "Usage: $0 [quick|medium|stress|custom]"
        echo ""
        echo "Benchmark types:"
        echo "  quick   - 30 seconds, light load (default)"
        echo "  medium  - 60 seconds, moderate load"
        echo "  stress  - 30 seconds, concurrent requests"
        echo "  custom  - Interactive mode"
        exit 1
        ;;
esac

echo ""
log_info "Benchmark complete!"

