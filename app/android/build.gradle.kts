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
// Diversi plugin (flutter_pcm_sound, just_audio, mobile_scanner, …) fissano un
// compileSdk vecchio nel proprio modulo Gradle — flutter_pcm_sound arriva al
// 33. Le librerie AndroidX che portano dentro ne richiedono almeno 34, e la
// build di release si ferma sul controllo delle AAR metadata. Qui allineiamo
// ogni modulo all'SDK dell'app dopo che il suo build script ha girato.
//
// Va registrato prima di `evaluationDependsOn(":app")` qui sotto: quel blocco
// valuta subito il progetto app, e `afterEvaluate` su un progetto già valutato
// è un errore.
subprojects {
    afterEvaluate {
        val androidExtension = project.extensions.findByName("android")
        if (androidExtension != null) {
            val setter = androidExtension.javaClass.methods.firstOrNull { method ->
                method.name == "compileSdkVersion" &&
                    method.parameterTypes.size == 1 &&
                    method.parameterTypes[0] == Int::class.javaPrimitiveType
            }
            setter?.invoke(androidExtension, 37)
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
