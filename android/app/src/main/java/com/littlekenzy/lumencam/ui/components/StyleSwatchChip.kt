package com.littlekenzy.lumencam.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.littlekenzy.lumencam.designsystem.glass.liquidGlass
import com.littlekenzy.lumencam.designsystem.theme.LocalGlassStyle
import com.littlekenzy.lumencam.designsystem.theme.LumenColors
import com.littlekenzy.lumencam.domain.model.FilterPreset

@Composable
fun StyleSwatchChip(
    preset: FilterPreset,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val style = LocalGlassStyle.current
    val shape = RoundedCornerShape(18.dp)
    Row(
        modifier
            .liquidGlass(shape, overGpuGlass = true)
            .background(if (selected) LumenColors.Gold.copy(alpha = 0.24f) else Color.Transparent)
            .then(if (selected) Modifier.border(1.2.dp, LumenColors.Gold, shape) else Modifier)
            .semantics {
                contentDescription = "风格 ${preset.displayName}"
                this.selected = selected
            }
            .clickable(role = Role.Tab, onClick = onClick)
            .padding(horizontal = 11.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Box(
            Modifier
                .size(10.dp)
                .clip(CircleShape)
                .background(Color(preset.swatchArgb))
                .border(0.8.dp, Color.White.copy(alpha = 0.6f), CircleShape),
        )
        Text(
            text = preset.displayName,
            style = MaterialTheme.typography.labelMedium,
            color = if (selected) LumenColors.Gold else style.content,
        )
    }
}
