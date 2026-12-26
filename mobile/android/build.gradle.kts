allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

// Flutter plugins such as vibration/file_picker still declare compileSdk 33/34.
// Force 37 after each plugin evaluates so AAR metadata checks succeed.
subprojects {
    afterEvaluate {
        val androidExt = extensions.findByName("android") ?: return@afterEvaluate
        val setCompileSdk = androidExt.javaClass.methods.firstOrNull {
            it.name == "setCompileSdk" && it.parameterCount == 1
        }
        if (setCompileSdk != null) {
            setCompileSdk.invoke(androidExt, 37)
        } else {
            androidExt.javaClass.methods.firstOrNull {
                it.name == "compileSdkVersion" && it.parameterCount == 1 && it.parameterTypes[0] == Int::class.javaPrimitiveType
            }?.invoke(androidExt, 37)
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
