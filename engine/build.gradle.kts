plugins {
    kotlin("jvm")
    application
}

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

application {
    mainClass.set("beammobile.engine.VerifyKt")
}

tasks.register<JavaExec>("verifyVehicles") {
    group = "verification"
    description = "Assemble real BeamNG vehicles from a content/vehicles folder and run physics harness"
    classpath = sourceSets["main"].runtimeClasspath
    mainClass.set("beammobile.engine.VerifyKt")
    args = listOf(project.findProperty("vehiclesDir")?.toString() ?: "E:/game/content/vehicles")
}
