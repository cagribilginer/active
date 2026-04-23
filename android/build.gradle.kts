import org.gradle.api.tasks.compile.JavaCompile
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import org.jetbrains.kotlin.gradle.tasks.KotlinJvmCompile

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
subprojects {
    project.evaluationDependsOn(":app")
}

fun Project.ensureNamespaceForLegacyAndroidPlugin() {
    // AGP 8+ requires namespace in every Android module.
    // Some older Flutter plugins in pub cache still omit it.
    val androidExt = extensions.findByName("android") ?: return

    try {
        val getNamespace = androidExt.javaClass.methods.firstOrNull {
            it.name == "getNamespace" && it.parameterCount == 0
        } ?: return
        val setNamespace = androidExt.javaClass.methods.firstOrNull {
            it.name == "setNamespace" && it.parameterCount == 1
        } ?: return

        val currentNamespace = getNamespace.invoke(androidExt) as? String
        if (!currentNamespace.isNullOrBlank()) {
            return
        }

        val manifest = file("src/main/AndroidManifest.xml")
        val manifestNamespace = if (manifest.exists()) {
            val text = manifest.readText()
            Regex("package\\s*=\\s*\"([^\"]+)\"")
                .find(text)
                ?.groupValues
                ?.getOrNull(1)
        } else {
            null
        }

        val fallbackNamespace = "dev.active.${name.replace('-', '_')}"
        setNamespace.invoke(androidExt, manifestNamespace ?: fallbackNamespace)
    } catch (_: Exception) {
        // Best-effort workaround for legacy plugin modules.
    }
}

subprojects {
    if (state.executed) {
        ensureNamespaceForLegacyAndroidPlugin()
    } else {
        afterEvaluate {
            ensureNamespaceForLegacyAndroidPlugin()
        }
    }
}

// Keep legacy plugin compile targets aligned (avoids Java/Kotlin mismatch errors).
subprojects {
    if (name == "ar_flutter_plugin") {
        tasks.withType<JavaCompile>().configureEach {
            sourceCompatibility = JavaVersion.VERSION_1_8.toString()
            targetCompatibility = JavaVersion.VERSION_1_8.toString()
        }
        tasks.withType<KotlinJvmCompile>().configureEach {
            compilerOptions.jvmTarget.set(JvmTarget.JVM_1_8)
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
