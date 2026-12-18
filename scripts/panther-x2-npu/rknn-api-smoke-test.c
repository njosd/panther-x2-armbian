#define _FILE_OFFSET_BITS 64
#include <errno.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "rknn_api.h"

static void report_error(const char *stage, int ret) {
    fprintf(stderr, "FAIL stage=%s ret=%d\n", stage, ret);
}

static double elapsed_ms(struct timespec start, struct timespec end) {
    return (double)(end.tv_sec - start.tv_sec) * 1000.0 +
           (double)(end.tv_nsec - start.tv_nsec) / 1000000.0;
}

int main(int argc, char **argv) {
    if (argc != 2) {
        fprintf(stderr, "Usage: %s MODEL.rknn\n", argv[0]);
        return 2;
    }

    int exit_code = 1;
    FILE *model_file = NULL;
    uint8_t *model_data = NULL;
    uint8_t *input_data = NULL;
    rknn_context ctx = 0;
    int ctx_created = 0;
    rknn_output *outputs = NULL;
    int outputs_acquired = 0;

    model_file = fopen(argv[1], "rb");
    if (!model_file) {
        fprintf(stderr, "FAIL stage=model-open errno=%d (%s)\n", errno, strerror(errno));
        goto cleanup;
    }
    if (fseek(model_file, 0, SEEK_END) != 0) {
        fprintf(stderr, "FAIL stage=model-seek\n");
        goto cleanup;
    }
    long model_length = ftell(model_file);
    if (model_length <= 0 || (uint64_t)model_length > UINT32_MAX) {
        fprintf(stderr, "FAIL stage=model-size bytes=%ld\n", model_length);
        goto cleanup;
    }
    rewind(model_file);
    model_data = (uint8_t *)malloc((size_t)model_length);
    if (!model_data || fread(model_data, 1, (size_t)model_length, model_file) != (size_t)model_length) {
        fprintf(stderr, "FAIL stage=model-read\n");
        goto cleanup;
    }
    fclose(model_file);
    model_file = NULL;

    int ret = rknn_init(&ctx, model_data, (uint32_t)model_length, 0, NULL);
    if (ret != RKNN_SUCC) {
        report_error("rknn_init", ret);
        goto cleanup;
    }
    ctx_created = 1;
    printf("PASS stage=rknn_init model_bytes=%ld\n", model_length);

    rknn_sdk_version sdk;
    memset(&sdk, 0, sizeof(sdk));
    ret = rknn_query(ctx, RKNN_QUERY_SDK_VERSION, &sdk, sizeof(sdk));
    if (ret == RKNN_SUCC) {
        printf("SDK api_version=%s driver_version=%s\n", sdk.api_version, sdk.drv_version);
    } else {
        report_error("rknn_query_sdk_version", ret);
    }

    rknn_input_output_num io_num;
    memset(&io_num, 0, sizeof(io_num));
    ret = rknn_query(ctx, RKNN_QUERY_IN_OUT_NUM, &io_num, sizeof(io_num));
    if (ret != RKNN_SUCC) {
        report_error("rknn_query_in_out_num", ret);
        goto cleanup;
    }
    if (io_num.n_input != 1 || io_num.n_output == 0) {
        fprintf(stderr, "FAIL stage=model-io input_count=%u output_count=%u (smoke harness requires one input)\n",
                io_num.n_input, io_num.n_output);
        goto cleanup;
    }

    rknn_tensor_attr input_attr;
    memset(&input_attr, 0, sizeof(input_attr));
    input_attr.index = 0;
    ret = rknn_query(ctx, RKNN_QUERY_INPUT_ATTR, &input_attr, sizeof(input_attr));
    if (ret != RKNN_SUCC) {
        report_error("rknn_query_input_attr", ret);
        goto cleanup;
    }
    if (input_attr.n_dims != 4 ||
        (input_attr.fmt != RKNN_TENSOR_NHWC && input_attr.fmt != RKNN_TENSOR_NCHW) ||
        input_attr.size == 0) {
        fprintf(stderr, "FAIL stage=input-contract dims=%u fmt=%d bytes=%u\n",
                input_attr.n_dims, input_attr.fmt, input_attr.size);
        goto cleanup;
    }

    input_data = (uint8_t *)malloc(input_attr.size);
    if (!input_data) {
        fprintf(stderr, "FAIL stage=input-alloc bytes=%u\n", input_attr.size);
        goto cleanup;
    }
    for (uint32_t i = 0; i < input_attr.size; ++i) {
        input_data[i] = (uint8_t)((i * 37u + 17u) & 0xffu);
    }

    rknn_input input;
    memset(&input, 0, sizeof(input));
    input.index = 0;
    input.buf = input_data;
    input.size = input_attr.size;
    input.pass_through = 0;
    input.type = RKNN_TENSOR_UINT8;
    input.fmt = input_attr.fmt;

    ret = rknn_inputs_set(ctx, 1, &input);
    if (ret != RKNN_SUCC) {
        report_error("rknn_inputs_set", ret);
        goto cleanup;
    }
    printf("PASS stage=rknn_inputs_set bytes=%u fmt=%s dims=",
           input_attr.size, get_format_string(input_attr.fmt));
    for (uint32_t i = 0; i < input_attr.n_dims; ++i) {
        printf("%s%u", i ? "x" : "", input_attr.dims[i]);
    }
    printf("\n");

    outputs = (rknn_output *)calloc(io_num.n_output, sizeof(rknn_output));
    if (!outputs) {
        fprintf(stderr, "FAIL stage=output-alloc count=%u\n", io_num.n_output);
        goto cleanup;
    }
    for (uint32_t i = 0; i < io_num.n_output; ++i) {
        outputs[i].index = i;
        outputs[i].want_float = 0;
        outputs[i].is_prealloc = 0;
    }

    struct timespec start, end;
    clock_gettime(CLOCK_MONOTONIC, &start);
    ret = rknn_run(ctx, NULL);
    if (ret != RKNN_SUCC) {
        report_error("rknn_run", ret);
        goto cleanup;
    }
    ret = rknn_outputs_get(ctx, io_num.n_output, outputs, NULL);
    if (ret != RKNN_SUCC) {
        report_error("rknn_outputs_get", ret);
        goto cleanup;
    }
    outputs_acquired = 1;
    clock_gettime(CLOCK_MONOTONIC, &end);

    for (uint32_t i = 0; i < io_num.n_output; ++i) {
        if (!outputs[i].buf || outputs[i].size == 0) {
            fprintf(stderr, "FAIL stage=output-validation index=%u bytes=%u\n", i, outputs[i].size);
            goto cleanup;
        }
        printf("OUTPUT index=%u bytes=%u first_byte=0x%02x\n",
               i, outputs[i].size, ((const uint8_t *)outputs[i].buf)[0]);
    }
    printf("PASS stage=rknn_run elapsed_ms=%.3f output_count=%u\n",
           elapsed_ms(start, end), io_num.n_output);
    exit_code = 0;

cleanup:
    if (outputs_acquired) {
        int release_ret = rknn_outputs_release(ctx, outputs ? io_num.n_output : 0, outputs);
        if (release_ret != RKNN_SUCC) {
            report_error("rknn_outputs_release", release_ret);
            exit_code = 1;
        }
    }
    if (ctx_created) {
        int destroy_ret = rknn_destroy(ctx);
        if (destroy_ret != RKNN_SUCC) {
            report_error("rknn_destroy", destroy_ret);
            exit_code = 1;
        }
    }
    if (model_file) fclose(model_file);
    free(outputs);
    free(input_data);
    free(model_data);
    if (exit_code == 0) {
        puts("RKNN API smoke test completed successfully.");
    }
    return exit_code;
}
