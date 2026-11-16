/* H.1 D1: GPU test shader blobs vs the generated hash table (tests/c/gpu/gpu_blob.h, tests/gpu/shaders/out/
   gpu_shaders.h). SHA-256 known-answer vectors; every table row loads + verifies in both containers; a flipped byte,
   an empty / short / wrong expected hash never verify. Exit = failed-check count; prints
   `blob_check: N checks, F failed`. Host C11 + stdio only; no GPU. */
#include "gpu/gpu_blob.h"

static int g_checks, g_failed;

static void check(int ok, const char *what)
{
    g_checks++;
    if (!ok) {
        g_failed++;
        printf("blob_check FAIL: %s\n", what);
    }
}

static void kat(const char *msg, size_t n, const char *want)
{
    char got[65];
    gpu_sha256_hex((const uint8_t *)msg, n, got);
    check(strcmp(got, want) == 0, want);
}

int main(void)
{
    /* FIPS 180-4 / NIST CAVP vectors: empty, "abc", the two-block 448-bit message, 55 / 56 / 64-byte padding edges. */
    kat("", 0, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");
    kat("abc", 3, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
    kat("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq", 56,
        "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1");
    {
        char a[200];
        memset(a, 'a', sizeof a);
        kat(a, 55, "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318");
        kat(a, 64, "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb");
        kat(a, 200, "c2a908d98f5df987ade41b5fce213067efbcc21ef2240212a41e54b5e7c28ae5");
    }

    check(GPU_SHADERS_BLOB_COUNT >= 6, "gpu_shaders.h lists >= 6 blobs");
    for (uint32_t i = 0; i < GPU_SHADERS_BLOB_COUNT; i++) {
        for (int spirv = 0; spirv < 2; spirv++) {
            const char *want = spirv ? gpu_shaders_blobs[i].spirv_sha256 : gpu_shaders_blobs[i].dxil_sha256;
            check(want && strlen(want) == 64, "table row carries a 64-digit sha256");
            Blob b;
            int loaded = load_blob(i, spirv, &b);
            check(loaded, spirv ? gpu_shaders_blobs[i].spirv : gpu_shaders_blobs[i].dxil);
            if (!loaded) continue;
            check(gpu_blob_verify(b.bytes, b.size, want), "loaded blob verifies");
            b.bytes[b.size / 2] ^= 0x01u;
            check(!gpu_blob_verify(b.bytes, b.size, want), "flipped byte rejected");
            b.bytes[b.size / 2] ^= 0x01u;
            check(!gpu_blob_verify(b.bytes, b.size - 1, want), "truncated blob rejected");
            check(!gpu_blob_verify(b.bytes, b.size, ""), "empty expected hash rejected");
            check(!gpu_blob_verify(b.bytes, b.size, NULL), "missing expected hash rejected");
            char other[65];
            memcpy(other, want, 65);
            other[0] = other[0] == '0' ? '1' : '0';
            check(!gpu_blob_verify(b.bytes, b.size, other), "wrong expected hash rejected");
            free(b.bytes);
        }
    }
    check(!load_blob(GPU_SHADERS_BLOB_COUNT, 0, &(Blob){ NULL, 0 }), "out-of-range row rejected");

    printf("blob_check: %d checks, %d failed\n", g_checks, g_failed);
    return g_failed > 255 ? 255 : g_failed;
}
