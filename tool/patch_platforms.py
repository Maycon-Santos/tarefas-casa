"""Ajustes nos arquivos gerados pelo `flutter create`."""
import pathlib
import re
import sys

root = pathlib.Path(__file__).resolve().parent.parent


def patch_android():
    kts = root / "android/app/build.gradle.kts"
    groovy = root / "android/app/build.gradle"
    f = kts if kts.exists() else groovy
    s = f.read_text()
    is_kts = f.suffix == ".kts"

    # 1) Desugaring (exigido pelo flutter_local_notifications).
    if "CoreLibraryDesugaringEnabled" not in s and "coreLibraryDesugaringEnabled" not in s:
        flag = ("isCoreLibraryDesugaringEnabled = true" if is_kts
                else "coreLibraryDesugaringEnabled true")
        if re.search(r"compileOptions\s*\{", s):
            s = re.sub(r"compileOptions\s*\{", "compileOptions {\n        " + flag, s, count=1)
        else:
            s = re.sub(r"android\s*\{", "android {\n    compileOptions {\n        " + flag + "\n    }", s, count=1)
        dep = ('coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")' if is_kts
               else "coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'")
        s += "\ndependencies {\n    " + dep + "\n}\n"

    # 1b) flutter_local_notifications/androidx exigem compilar contra a API 37
    #     (não muda em quais celulares o app instala; isso é o minSdk).
    s = re.sub(r"compileSdk\s*=\s*flutter\.compileSdkVersion", "compileSdk = 37", s)
    s = re.sub(r"compileSdkVersion\s+flutter\.compileSdkVersion", "compileSdkVersion 37", s)

    # 2) Assinatura fixa: permite atualizar o app sem desinstalar (e sem
    #    perder os dados). A chave fica em tool/signing/.
    if 'create("release")' not in s and "release {\n            storeFile" not in s:
        if is_kts:
            block = '''signingConfigs {
        create("release") {
            storeFile = file("../../tool/signing/release.jks")
            storePassword = "tarefascasa"
            keyAlias = "tarefas"
            keyPassword = "tarefascasa"
        }
    }

    buildTypes {'''
        else:
            block = '''signingConfigs {
        release {
            storeFile file("../../tool/signing/release.jks")
            storePassword "tarefascasa"
            keyAlias "tarefas"
            keyPassword "tarefascasa"
        }
    }

    buildTypes {'''
        s = re.sub(r"buildTypes\s*\{", block, s, count=1)
        s = re.sub(r'signingConfig\s*=?\s*signingConfigs\.(getByName\("debug"\)|debug)',
                   'signingConfig = signingConfigs.getByName("release")' if is_kts
                   else "signingConfig signingConfigs.release", s)
    f.write_text(s)
    print("android: ok ->", f.name)


def patch_linux():
    cc = root / "linux/runner/my_application.cc"
    if cc.exists():
        s = cc.read_text().replace('"tarefas_casa"', '"Tarefas de Casa"')
        cc.write_text(s)
        print("linux: ok")


def remove_template_test():
    t = root / "test/widget_test.dart"
    if t.exists() and "MyApp" in t.read_text():
        t.unlink()
        print("removido test/widget_test.dart do modelo")


patch_android()
patch_linux()
remove_template_test()
sys.exit(0)
