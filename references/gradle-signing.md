# build.gradle.kts の署名設定

`<repo>` と `<指紋>` を置き換える。ネイティブAndroidは `app/build.gradle.kts` に書き、`keyRoot = rootProject.projectDir`。
Flutterは `android/app/build.gradle.kts` に書き、`keyRoot = rootProject.projectDir.parentFile` とし、Templateの既存の署名設定（key.properties、1Password参照）は置き換える。

```kotlin
import java.security.KeyStore
import java.security.MessageDigest
import java.util.Properties

val keyRoot = rootProject.projectDir
val keystoreFile = keyRoot.resolve(".local/<repo>.keystore")
val propsFile = keyRoot.resolve(".local/signing.properties")
if (!keystoreFile.isFile || !propsFile.isFile) {
    throw GradleException("Refusing to build: signing key not found. Restore it from 1Password.")
}
val signingProps = Properties().apply { propsFile.inputStream().use { load(it) } }
val expectedCertSha256 = "<指紋>"
val actualCertSha256 = KeyStore.getInstance("PKCS12").run {
    keystoreFile.inputStream().use { load(it, signingProps.getProperty("storePassword").toCharArray()) }
    val cert = getCertificate(signingProps.getProperty("keyAlias"))
        ?: throw GradleException("Refusing to build: signing key alias not found.")
    MessageDigest.getInstance("SHA-256").digest(cert.encoded).joinToString("") { "%02x".format(it) }
}
if (actualCertSha256 != expectedCertSha256) {
    throw GradleException("Refusing to build: signing certificate is $actualCertSha256, expected $expectedCertSha256.")
}

android {
    signingConfigs {
        create("persistent") {
            storeFile = keystoreFile
            storePassword = signingProps.getProperty("storePassword")
            keyAlias = signingProps.getProperty("keyAlias")
            keyPassword = signingProps.getProperty("keyPassword")
        }
    }
    buildTypes {
        debug { signingConfig = signingConfigs.getByName("persistent") }
        release { signingConfig = signingConfigs.getByName("persistent") }
    }
}
```
