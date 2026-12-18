#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/rknn_api.h" <<'EOF'
#ifndef TEST_RKNN_API_H
#define TEST_RKNN_API_H
#include <stdint.h>
#define RKNN_SUCC 0
#define RKNN_QUERY_SDK_VERSION 5
#define RKNN_QUERY_IN_OUT_NUM 0
#define RKNN_QUERY_INPUT_ATTR 1
typedef uint64_t rknn_context;
typedef enum { RKNN_TENSOR_NCHW = 0, RKNN_TENSOR_NHWC = 1, RKNN_TENSOR_UNDEFINED = 3 } rknn_tensor_format;
typedef enum { RKNN_TENSOR_UINT8 = 3 } rknn_tensor_type;
typedef struct { char api_version[256]; char drv_version[256]; } rknn_sdk_version;
typedef struct { uint32_t n_input; uint32_t n_output; } rknn_input_output_num;
typedef struct {
  uint32_t index, n_dims, dims[16];
  char name[256];
  uint32_t n_elems, size;
  rknn_tensor_format fmt;
  rknn_tensor_type type;
  int qnt_type, fl, zp;
  float scale;
  uint32_t w_stride, size_with_stride;
  uint8_t pass_through;
  uint32_t h_stride;
} rknn_tensor_attr;
typedef struct {
  uint32_t index; void *buf; uint32_t size; uint8_t pass_through;
  rknn_tensor_type type; rknn_tensor_format fmt;
} rknn_input;
typedef struct { uint8_t want_float, is_prealloc; uint32_t index; void *buf; uint32_t size; } rknn_output;
typedef struct { int unused; } rknn_run_extend;
typedef struct { int unused; } rknn_output_extend;
static inline const char *get_format_string(rknn_tensor_format fmt) {
  return fmt == RKNN_TENSOR_NCHW ? "NCHW" : fmt == RKNN_TENSOR_NHWC ? "NHWC" : "UNDEFINED";
}
int rknn_init(rknn_context *, void *, uint32_t, uint32_t, void *);
int rknn_query(rknn_context, int, void *, uint32_t);
int rknn_inputs_set(rknn_context, uint32_t, rknn_input *);
int rknn_run(rknn_context, rknn_run_extend *);
int rknn_outputs_get(rknn_context, uint32_t, rknn_output *, rknn_output_extend *);
int rknn_outputs_release(rknn_context, uint32_t, rknn_output *);
int rknn_destroy(rknn_context);
#endif
EOF

cc -std=c11 -D_POSIX_C_SOURCE=200809L -O2 -Wall -Wextra -Werror \
  -fsyntax-only -I "$TMP" "$ROOT/scripts/panther-x2-npu/rknn-api-smoke-test.c"

echo "RKNN C API smoke harness syntax check passed against the pinned API surface stub"
