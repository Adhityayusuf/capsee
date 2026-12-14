package com.example.capsee;

import android.os.Bundle;
import androidx.test.platform.app.InstrumentationRegistry;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.junit.runners.Parameterized;
import org.junit.runners.Parameterized.Parameters;
import pl.leancode.patrol.PatrolJUnitRunner;

// Runner Patrol: setiap patrolTest() di patrol_test/ dijalankan sebagai
// satu test instrumentasi Android. Lihat https://patrol.leancode.co/documentation
//
// Tambahan untuk tool/e2e/run_e2e.py (build sekali, jalankan berkali-kali
// lewat `adb shell am instrument` tanpa Gradle):
//   -e capseeList true  -> hanya mendaftar nama test (urut), tidak menjalankan
//   -e capseeIndex N    -> hanya menjalankan test ke-N (mulai 0)
// Tanpa argumen tersebut perilakunya sama dengan host test standar Patrol.
@RunWith(Parameterized.class)
public class MainActivityTest {
    @Parameters(name = "{0}")
    public static Object[] testCases() {
        PatrolJUnitRunner instrumentation = (PatrolJUnitRunner) InstrumentationRegistry.getInstrumentation();
        instrumentation.setUp(MainActivity.class);
        instrumentation.waitForPatrolAppService();
        Object[] semua = instrumentation.listDartTests();

        String indeks = argumen().getString("capseeIndex");
        if (indeks == null || indeks.trim().isEmpty()) {
            return semua;
        }
        int i = Integer.parseInt(indeks.trim());
        if (i < 0 || i >= semua.length) {
            throw new IllegalArgumentException(
                "capseeIndex " + i + " di luar rentang, jumlah test: " + semua.length);
        }
        return new Object[]{semua[i]};
    }

    private static Bundle argumen() {
        return InstrumentationRegistry.getArguments();
    }

    public MainActivityTest(String dartTestName) {
        this.dartTestName = dartTestName;
    }

    private final String dartTestName;

    @Test
    public void runDartTest() {
        if ("true".equalsIgnoreCase(argumen().getString("capseeList"))) {
            return; // Mode daftar: nama test sudah tercetak di status instrumentasi.
        }
        PatrolJUnitRunner instrumentation = (PatrolJUnitRunner) InstrumentationRegistry.getInstrumentation();
        instrumentation.runDartTest(dartTestName);
    }
}
