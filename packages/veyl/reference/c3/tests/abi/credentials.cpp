// Independent actual Windows SDK layout/constant oracle; no credential calls.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <wincred.h>
#include <stddef.h>
#include <stdint.h>
extern "C" uint32_t credentials_c_fact(uint32_t index) {
    static const uint32_t facts[] = {
        sizeof(CREDENTIALW), alignof(CREDENTIALW), offsetof(CREDENTIALW, Flags),
        offsetof(CREDENTIALW, Type), offsetof(CREDENTIALW, TargetName),
        offsetof(CREDENTIALW, Comment), offsetof(CREDENTIALW, LastWritten),
        offsetof(CREDENTIALW, CredentialBlobSize), offsetof(CREDENTIALW, CredentialBlob),
        offsetof(CREDENTIALW, Persist), offsetof(CREDENTIALW, AttributeCount),
        offsetof(CREDENTIALW, Attributes), offsetof(CREDENTIALW, TargetAlias),
        offsetof(CREDENTIALW, UserName), CRED_TYPE_GENERIC, CRED_PERSIST_LOCAL_MACHINE,
        CRED_MAX_CREDENTIAL_BLOB_SIZE, CRED_MAX_USERNAME_LENGTH, ERROR_NOT_FOUND
    };
    return index < sizeof(facts)/sizeof(facts[0]) ? facts[index] : UINT32_MAX;
}
