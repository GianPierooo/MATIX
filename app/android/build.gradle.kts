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
// AGP 9 revisa la metadata AAR también en los módulos de plugins: si uno
// compila contra una API vieja (file_picker, contra 34) y depende de otro que
// pide 36, el build falla. Subimos el compileSdk de todos los plugins a 36.
// Solo afecta la compilación; el minSdk y el targetSdk de cada uno no cambian.
// Va antes de evaluationDependsOn para registrar el afterEvaluate a tiempo.
subprojects {
    if (project.name != "app") {
        afterEvaluate {
            extensions.findByType(com.android.build.gradle.LibraryExtension::class.java)?.let { lib ->
                if ((lib.compileSdk ?: 0) < 36) lib.compileSdk = 36
            }
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
