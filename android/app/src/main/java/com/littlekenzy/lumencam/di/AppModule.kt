package com.littlekenzy.lumencam.di

import android.content.Context
import com.littlekenzy.lumencam.data.media.MediaStoreRepository
import com.littlekenzy.lumencam.data.processing.GpuImageProcessor
import com.littlekenzy.lumencam.data.settings.DataStoreSettingsRepository
import com.littlekenzy.lumencam.domain.model.DeviceTier
import com.littlekenzy.lumencam.domain.repository.DeviceProfileRepository
import com.littlekenzy.lumencam.domain.repository.ImageProcessor
import com.littlekenzy.lumencam.domain.repository.MediaRepository
import com.littlekenzy.lumencam.domain.repository.SettingsRepository
import com.littlekenzy.lumencam.domain.usecase.DeleteMediaUseCase
import com.littlekenzy.lumencam.domain.usecase.ExportEditedImageUseCase
import com.littlekenzy.lumencam.domain.usecase.ObserveGalleryUseCase
import com.littlekenzy.lumencam.rendering.processing.OffscreenImageProcessor
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import javax.inject.Singleton

/** 独立相册只配置系统媒体库、编辑器与原有离线渲染管线。 */
@Module
@InstallIn(SingletonComponent::class)
object AppModule {

    @Provides @Singleton
    fun deviceProfileRepository(@ApplicationContext context: Context) = AlbumDeviceProfile(context)

    @Provides @Singleton
    fun profiles(repo: AlbumDeviceProfile): DeviceProfileRepository = repo

    @Provides @Singleton
    fun settingsRepository(@ApplicationContext context: Context): SettingsRepository = DataStoreSettingsRepository(context)

    @Provides @Singleton
    fun mediaRepository(@ApplicationContext context: Context): MediaRepository = MediaStoreRepository(context)

    @Provides @Singleton
    fun offscreenProcessor(@ApplicationContext context: Context) = OffscreenImageProcessor(context)

    @Provides @Singleton
    fun imageProcessor(
        @ApplicationContext context: Context,
        gpu: OffscreenImageProcessor,
        repo: AlbumDeviceProfile,
    ): ImageProcessor = GpuImageProcessor(context, gpu) { repo.currentTier() == DeviceTier.HIGH }

    @Provides fun observeGalleryUseCase(media: MediaRepository) = ObserveGalleryUseCase(media)
    @Provides fun deleteMediaUseCase(media: MediaRepository) = DeleteMediaUseCase(media)
    @Provides
    fun exportEditedImageUseCase(@ApplicationContext context: Context, processor: ImageProcessor, media: MediaRepository) =
        ExportEditedImageUseCase(processor, media) { context.cacheDir }
}
