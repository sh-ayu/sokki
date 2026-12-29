// Java と Blood の間の薄い JNI。文字列はすべて UTF-8 の byte[] で渡す。
#include <jni.h>
#include <stdint.h>
#include <stdlib.h>

uint64_t sokki_line(const uint8_t *id, size_t id_len, const uint8_t *text, size_t text_len, int64_t now, uint8_t *out, size_t cap);
uint64_t sokki_push(const uint8_t *log, size_t log_len, uint8_t *out, size_t cap);
uint64_t sokki_settle(const uint8_t *log, size_t log_len, const uint8_t *sent, size_t sent_len, const uint8_t *reply, size_t reply_len, uint8_t *out, size_t cap);

typedef struct { jbyteArray array; jbyte *data; jsize len; } Bytes;
static Bytes hold(JNIEnv *env, jbyteArray a) {
    return (Bytes){ a, (*env)->GetByteArrayElements(env, a, NULL), (*env)->GetArrayLength(env, a) };
}
static void drop(JNIEnv *env, Bytes b) { if (b.data) (*env)->ReleaseByteArrayElements(env, b.array, b.data, JNI_ABORT); }
#define ARG(b) (const uint8_t *)(b).data, (size_t)(b).len

static jbyteArray wrap(JNIEnv *env, uint8_t *out, uint64_t n) {
    jbyteArray r = n && out ? (*env)->NewByteArray(env, (jsize)n) : NULL;
    if (r) (*env)->SetByteArrayRegion(env, r, 0, (jsize)n, (const jbyte *)out);
    free(out);
    return r;
}

static jbyteArray JNICALL core_line(JNIEnv *env, jclass c, jbyteArray id, jbyteArray text, jlong now) {
    (void)c;
    Bytes i = hold(env, id), t = hold(env, text);
    uint64_t n = sokki_line(ARG(i), ARG(t), now, NULL, 0);
    uint8_t *out = n ? malloc(n) : NULL;
    if (out) sokki_line(ARG(i), ARG(t), now, out, n);
    drop(env, i); drop(env, t);
    return wrap(env, out, n);
}

static jbyteArray JNICALL core_push(JNIEnv *env, jclass c, jbyteArray log) {
    (void)c;
    Bytes l = hold(env, log);
    uint64_t n = sokki_push(ARG(l), NULL, 0);
    uint8_t *out = n ? malloc(n) : NULL;
    if (out) sokki_push(ARG(l), out, n);
    drop(env, l);
    return wrap(env, out, n);
}

static jbyteArray JNICALL core_settle(JNIEnv *env, jclass c, jbyteArray log, jbyteArray sent, jbyteArray reply) {
    (void)c;
    Bytes l = hold(env, log), s = hold(env, sent), r = hold(env, reply);
    uint64_t n = sokki_settle(ARG(l), ARG(s), ARG(r), NULL, 0);
    uint8_t *out = n ? malloc(n) : NULL;
    if (out) sokki_settle(ARG(l), ARG(s), ARG(r), out, n);
    drop(env, l); drop(env, s); drop(env, r);
    return wrap(env, out, n);
}

// Blood の描画スレッドから Java へ。BloodView のスレッドは JVM に接続済み。
static JavaVM *vm;
static jclass core;
static void call(const char *name, const uint8_t *data, size_t n) {
    JNIEnv *env = NULL;
    if (!vm || (*vm)->GetEnv(vm, (void **)&env, JNI_VERSION_1_6) != JNI_OK) return;
    jmethodID m = (*env)->GetStaticMethodID(env, core, name, "([B)V");
    jbyteArray a = m ? (*env)->NewByteArray(env, (jsize)n) : NULL;
    if (a) {
        if (n) (*env)->SetByteArrayRegion(env, a, 0, (jsize)n, (const jbyte *)data);
        (*env)->CallStaticVoidMethod(env, core, m, a);
        (*env)->DeleteLocalRef(env, a);
    }
    if ((*env)->ExceptionCheck(env)) { (*env)->ExceptionDescribe(env); (*env)->ExceptionClear(env); }
}
void sokki_java_open_url(const uint8_t *url, size_t n) { call("openUrl", url, n); }
void sokki_java_changed(void) { call("changed", NULL, 0); }
void sokki_java_look(void) { call("look", NULL, 0); }

// Blood の cdylib は Java_* を公開しないため、読み込み時に登録する。
int32_t sokki_java_register(uint64_t java_vm) {
    static const JNINativeMethod methods[] = {
        { "line", "([B[BJ)[B", (void *)core_line },
        { "push", "([B)[B", (void *)core_push },
        { "settle", "([B[B[B)[B", (void *)core_settle },
    };
    JNIEnv *env = NULL;
    vm = (JavaVM *)(uintptr_t)java_vm;
    if ((*vm)->GetEnv(vm, (void **)&env, JNI_VERSION_1_6) != JNI_OK) return 0;
    jclass c = (*env)->FindClass(env, "space/sokki/Core");
    if (!c || (*env)->RegisterNatives(env, c, methods, sizeof methods / sizeof *methods) != JNI_OK) return 0;
    core = (*env)->NewGlobalRef(env, c);
    return core != NULL;
}
