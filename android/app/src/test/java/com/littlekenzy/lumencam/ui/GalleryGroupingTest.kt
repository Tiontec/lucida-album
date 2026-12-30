package com.littlekenzy.lumencam.ui

import com.littlekenzy.lumencam.domain.model.*
import com.littlekenzy.lumencam.ui.gallery.pinchColumns
import org.junit.Assert.*
import org.junit.Test

class GalleryGroupingTest {

    @Test fun groupThirteenThousandWithoutDroppingPhotos() {
        val items=(1L..13005L).map {
            MediaItem(it, "content://sample/$it", MediaType.PHOTO, "$it.jpg","image/jpeg",
                if(it==1L) 0L else if(it%2==0L) 1705000000000L else 1715000000000L,320,480)
        }
        val groups=com.littlekenzy.lumencam.ui.gallery.byMonth(items)
        assertEquals(3,groups.size)
        assertEquals(13005,groups.values.flatten().map { it.id }.distinct().size)
        assertSame(items.first(),groups.getValue("日期未知").single())
    }

    @Test fun zoomDensityAndJitter() {
        assertEquals(2,pinchColumns(4,4f/2))
        assertEquals(6,pinchColumns(4,4f/0.4f))
        assertEquals(4,pinchColumns(4,3.48f))
        assertEquals(3,pinchColumns(3,3.52f))
        assertEquals(4,pinchColumns(4,Float.NaN))
    }
}
