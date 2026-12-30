package com.littlekenzy.lumencam.di

import android.app.ActivityManager
import android.content.Context
import android.os.Build
import com.littlekenzy.lumencam.domain.model.DeviceProfile
import com.littlekenzy.lumencam.domain.model.DeviceSpecs
import com.littlekenzy.lumencam.domain.model.DeviceTierClassifier
import com.littlekenzy.lumencam.domain.model.HardwareLevel
import com.littlekenzy.lumencam.domain.repository.DeviceProfileRepository
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/** 与相机共用分级算法，但不探测相机或打开镜头。硬件等级未知时采用保守值。 */
class AlbumDeviceProfile(private val context: Context) : DeviceProfileRepository {
    private val detected by lazy {
        val am = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val mem = ActivityManager.MemoryInfo().also { am.getMemoryInfo(it) }
        val cores = Runtime.getRuntime().availableProcessors()
        val peakKhz = (0 until cores).maxOfOrNull { i ->
            runCatching {
                File("/sys/devices/system/cpu/cpu$i/cpufreq/cpuinfo_max_freq").readText().trim().toInt()
            }.getOrDefault(0)
        } ?: 0
        val specs = DeviceSpecs(
            totalRamMb = mem.totalMem / (1024 * 1024),
            cpuCores = cores,
            maxCpuFreqMhz = peakKhz / 1000,
            sdkInt = Build.VERSION.SDK_INT,
            isLowRamDevice = am.isLowRamDevice,
            mediaPerformanceClass = if (Build.VERSION.SDK_INT >= 31) Build.VERSION.MEDIA_PERFORMANCE_CLASS else 0,
            bestHardwareLevel = HardwareLevel.LEGACY,
            glesVersionMajor = am.deviceConfigurationInfo.reqGlEsVersion shr 16,
        )
        DeviceProfile(specs, DeviceTierClassifier.classify(specs), emptyList(), emptyMap())
    }

    fun currentTier() = detected.detectedTier
    override suspend fun profile() = withContext(Dispatchers.IO) { detected }
}
