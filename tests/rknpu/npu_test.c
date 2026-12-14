#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include "rknn_api.h"

#define CHECK(call) do { \
    int ret = (call); \
    printf("%s => %d\n", #call, ret); \
    if (ret != RKNN_SUCC) { \
        fprintf(stderr, "FAILED at line %d\n", __LINE__); \
        goto cleanup; \
    } \
} while (0)

int main(void)
{
    int rc = 1;
    int initialized = 0;
    int outputs_acquired = 0;

    FILE *fp = NULL;
    void *model = NULL;
    uint8_t *input_data = NULL;
    rknn_context ctx = 0;
    rknn_output *outputs = NULL;

    uint32_t output_count = 0;

    fp = fopen("mobilenet_v1.rknn", "rb");
    if (!fp) {
        perror("fopen model");
        goto cleanup;
    }

    if (fseek(fp, 0, SEEK_END) != 0)
        goto cleanup;

    long model_size = ftell(fp);

    if (model_size <= 0 || model_size > UINT32_MAX)
        goto cleanup;

    rewind(fp);

    model = malloc((size_t)model_size);
    if (!model ||
        fread(model, 1, (size_t)model_size, fp) !=
        (size_t)model_size) {
        fprintf(stderr, "Model read failed\n");
        goto cleanup;
    }

    fclose(fp);
    fp = NULL;

    printf("MODEL_SIZE=%ld\n", model_size);

    CHECK(rknn_init(&ctx, model,
                    (uint32_t)model_size, 0, NULL));
    initialized = 1;

    rknn_sdk_version version = {0};

    CHECK(rknn_query(ctx, RKNN_QUERY_SDK_VERSION,
                     &version, sizeof(version)));

    printf("RKNN_API_VERSION=%s\n", version.api_version);
    printf("RKNN_DRIVER_VERSION=%s\n", version.drv_version);

    rknn_input_output_num io = {0};

    CHECK(rknn_query(ctx, RKNN_QUERY_IN_OUT_NUM,
                     &io, sizeof(io)));

    printf("INPUT_COUNT=%u OUTPUT_COUNT=%u\n",
           io.n_input, io.n_output);

    if (io.n_input != 1 || io.n_output == 0) {
        fprintf(stderr, "Unexpected model input/output count\n");
        goto cleanup;
    }

    rknn_tensor_attr in_attr = {0};
    in_attr.index = 0;

    CHECK(rknn_query(ctx, RKNN_QUERY_INPUT_ATTR,
                     &in_attr, sizeof(in_attr)));

    printf("INPUT_NAME=%s DIMS=", in_attr.name);

    for (uint32_t i = 0; i < in_attr.n_dims; i++)
        printf("%s%u", i ? "x" : "", in_attr.dims[i]);

    printf(" TYPE=%d FORMAT=%d SIZE=%u\n",
           in_attr.type, in_attr.fmt, in_attr.size);

    /*
     * This test supplies a zero-filled 224x224 RGB NHWC image.
     * The bundled MobileNet V1 model expects INT8 NHWC input.
     */
    if (in_attr.n_dims != 4 ||
        in_attr.dims[0] != 1 ||
        in_attr.dims[1] != 224 ||
        in_attr.dims[2] != 224 ||
        in_attr.dims[3] != 3 ||
        in_attr.type != RKNN_TENSOR_INT8 ||
        in_attr.fmt != RKNN_TENSOR_NHWC) {
        fprintf(stderr,
          "Model input does not match expected INT8 NHWC 1x224x224x3\n");
        goto cleanup;
    }

    const uint32_t input_size = 224U * 224U * 3U;

    input_data = calloc(1, input_size);
    if (!input_data) {
        fprintf(stderr, "Input allocation failed\n");
        goto cleanup;
    }

    rknn_input input = {0};
    input.index = 0;
    input.buf = input_data;
    input.size = input_size;
    input.pass_through = 0;
    input.type = RKNN_TENSOR_INT8;
    input.fmt = RKNN_TENSOR_NHWC;

    CHECK(rknn_inputs_set(ctx, 1, &input));

    printf("INPUT_SET_SUCCESS\n");

    CHECK(rknn_run(ctx, NULL));

    printf("INFERENCE_RUN_SUCCESS\n");

    output_count = io.n_output;
    outputs = calloc(output_count, sizeof(rknn_output));

    if (!outputs) {
        fprintf(stderr, "Output allocation failed\n");
        goto cleanup;
    }

    for (uint32_t i = 0; i < output_count; i++) {
        outputs[i].index = i;
        outputs[i].want_float = 0;
        outputs[i].is_prealloc = 0;
    }

    CHECK(rknn_outputs_get(ctx, output_count, outputs, NULL));
    outputs_acquired = 1;

    for (uint32_t i = 0; i < output_count; i++) {
        rknn_tensor_attr attr = {0};
        attr.index = i;

        int qr = rknn_query(ctx, RKNN_QUERY_OUTPUT_ATTR,
                            &attr, sizeof(attr));

        printf("OUTPUT[%u] query=%d name=%s size=%u dims=",
               i, qr, attr.name, outputs[i].size);

        for (uint32_t j = 0; j < attr.n_dims; j++)
            printf("%s%u", j ? "x" : "", attr.dims[j]);

        printf("\n");
    }

    printf("NPU_INFERENCE_SUCCESS\n");
    rc = 0;

cleanup:
    if (outputs_acquired)
        rknn_outputs_release(ctx, output_count, outputs);

    free(outputs);

    if (initialized)
        rknn_destroy(ctx);

    free(input_data);
    free(model);

    if (fp)
        fclose(fp);

    return rc;
}
