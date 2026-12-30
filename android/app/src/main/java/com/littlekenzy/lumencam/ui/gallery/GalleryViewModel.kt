package com.littlekenzy.lumencam.ui.gallery

import android.content.Context
import android.content.Intent
import android.content.IntentSender
import android.net.Uri
import android.os.Build
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.receiveAsFlow
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.littlekenzy.lumencam.domain.model.MediaItem
import com.littlekenzy.lumencam.domain.model.MediaType
import com.littlekenzy.lumencam.domain.repository.MediaRepository
import com.littlekenzy.lumencam.domain.usecase.DeleteMediaUseCase
import com.littlekenzy.lumencam.domain.usecase.ObserveGalleryUseCase
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.mapLatest
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import javax.inject.Inject

internal data class GalleryState(
    val loading: Boolean = true,
    val items: List<MediaItem> = emptyList(),
    val groups: List<CollectionGroup> = emptyList(),
    val timeline: Timeline = Timeline(),
    val filter: LibraryFilter = LibraryFilter(),
)

/** Keep insertion order of the descending MediaStore query. Reuse existing items. */
internal fun byMonth(items: List<MediaItem>): Map<String, List<MediaItem>> {
    val cal = java.util.Calendar.getInstance()
    val sections = linkedMapOf<String, MutableList<MediaItem>>()
    var previous = -1
    var label = ""
    for (item in items) {
        cal.timeInMillis = item.dateTakenMs
        val year = cal.get(java.util.Calendar.YEAR)
        val month = cal.get(java.util.Calendar.MONTH) + 1
        val code = if (item.dateTakenMs <= 0) 0 else year * 100 + month
        if (code != previous) {
            previous = code
            label = if (code == 0) "日期未知" else "${year}年${month}月"
        }
        sections.getOrPut(label) { ArrayList() }.add(item)
    }
    return sections
}

@HiltViewModel
class GalleryViewModel @Inject constructor(
    @dagger.hilt.android.qualifiers.ApplicationContext context: Context,
    observeGallery: ObserveGalleryUseCase,
    private val deleteMedia: DeleteMediaUseCase,
    private val mediaRepo: MediaRepository,
) : ViewModel() {

    private val _selection = MutableStateFlow<Set<Long>>(emptySet())
    val selection: StateFlow<Set<Long>> = _selection.asStateFlow()

    private val memberships = context.getSharedPreferences("galleryImports",0)
    private val cardRevision = MutableStateFlow(0)
    private val revision = MutableStateFlow(0)
    fun refresh() { revision.value++ }

    private val filter = MutableStateFlow(LibraryFilter())
    internal fun browse(value: LibraryFilter) {
        clearSelection()
        filter.value = value
    }

    // One activity-scoped observer. Build metadata off the main thread, never re-query for a tab switch.
    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    internal val state: StateFlow<GalleryState> = revision.flatMapLatest { observeGallery() }
        .distinctUntilChanged()
        .combine(cardRevision) { items,_ -> items }
        .mapLatest { items -> withContext(Dispatchers.Default) { GalleryIndex(items,cards=memberships.all) } }
        .combine(filter) { index, filter -> index to filter }
        .mapLatest { (index, filter) ->
            val result = withContext(Dispatchers.Default) {
                val visible = index.filter(filter).asReversed()
                GalleryState(false,visible,index.groups,
                    index.makeTimeline(visible),filter)
            }
            if (_selection.value.isNotEmpty()) {
                val valid = result.items.mapTo(hashSetOf()) { it.id }
                _selection.value = _selection.value.intersect(valid)
            }
            result
        }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(0,0), GalleryState())

    private val _deleteRequests = Channel<IntentSender>(Channel.BUFFERED)
    val deleteRequests = _deleteRequests.receiveAsFlow()
    private var deleteResult: CompletableDeferred<Boolean>? = null
    private var deleting = false

    fun onDeleteResult(granted: Boolean) { deleteResult?.complete(granted) }

    private suspend fun requestDelete(sender: IntentSender): Boolean {
        val result = CompletableDeferred<Boolean>()
        deleteResult = result
        return try {
            _deleteRequests.send(sender)
            result.await()
        } finally {
            deleteResult = null
        }
    }

    private val _errors = MutableSharedFlow<String>(extraBufferCapacity = 1)
    val errors: SharedFlow<String> = _errors

    fun toggleSelection(id: Long) = _selection.value.let { s -> _selection.value = if (id in s) s - id else s + id }
    fun clearSelection() { _selection.value = emptySet() }

    fun delete(items: List<MediaItem>) = viewModelScope.launch {
        if (deleting || items.isEmpty()) return@launch
        deleting = true
        try {
            if (Build.VERSION.SDK_INT == Build.VERSION_CODES.Q) {
                // Android 10 grants access to one foreign file at a time. It does not perform the delete.
                val uris = items.flatMap { listOfNotNull(it.uri, it.rawCompanionUri, it.liveVideoUri) }.distinct()
                for (uri in uris) {
                    val prompt = mediaRepo.delete(listOf(uri)) ?: continue
                    if (!requestDelete(prompt)) return@launch
                    check(mediaRepo.delete(listOf(uri)) == null) { "未取得删除权限" }
                }
            } else {
                // On 11+ the system deletes the full batch after approval.
                deleteMedia(items)?.let { requestDelete(it) }
            }
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (failure: Exception) {
            _errors.tryEmit("删除失败：${failure.message}")
        } finally {
            deleting = false
            clearSelection()
            refresh()
        }
    }

    fun deleteSelected() = delete(state.value.items.filter { it.id in _selection.value })

    /** 相册页「导入」：把系统选择器返回的 uri 拷贝进「液态相机」相册。 */
    fun importUris(uris: List<Uri>, toCard: Boolean) {
        val f = filter.value
        val card = when {
            !toCard -> null
            f.folder.isNotBlank() -> "f:${f.folder}"
            f.category.isNotBlank() && f.category != "由澄影拍摄" -> "c:${f.category}"
            else -> null
        }
        if (uris.isEmpty()) return
        viewModelScope.launch {
            var ok = 0
            uris.forEach { u ->
                runCatching { mediaRepo.importFromUri(u.toString()) }.getOrNull()?.let {
                    if (card != null) memberships.edit().putString(it.displayName,card).apply()
                    ok++
                }
            }
            if (card != null && ok>0) cardRevision.value++
            _errors.tryEmit(if (ok > 0) "已导入 $ok 个文件" else "导入失败")
        }
    }
}

/** Share sheet for one or many items (content URIs with temporary read grants). */
fun shareMedia(context: Context, items: List<MediaItem>) {
    if (items.isEmpty()) return
    val uris = ArrayList(items.map { Uri.parse(it.uri) })
    val mime = when {
        items.all { it.type == MediaType.PHOTO } -> "image/*"
        items.all { it.type == MediaType.VIDEO } -> "video/*"
        else -> "*/*"
    }
    val intent = if (uris.size == 1) {
        Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_STREAM, uris.first())
    } else {
        Intent(Intent.ACTION_SEND_MULTIPLE).putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
    }.setType(mime).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    context.startActivity(Intent.createChooser(intent, "分享").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
}
