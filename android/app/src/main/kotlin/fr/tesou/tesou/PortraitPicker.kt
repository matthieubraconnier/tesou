package fr.tesou.tesou

import android.app.Activity
import android.content.ContentResolver
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.media.ThumbnailUtils
import android.net.Uri
import android.os.Build
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/** Read a single granted content URI. No path, EXIF or original file is persisted. */
class PortraitPicker(private val activity: Activity) {
    private val request = 4826
    private var pending: MethodChannel.Result? = null

    fun choose(result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "Selection in progress", null)
            return
        }
        pending = result
        try {
            val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "image/*"
            }
            activity.startActivityForResult(intent, request)
        } catch (_: Exception) {
            pending = null
            result.error("picker", "Picker unavailable", null)
        }
    }

    fun handle(code: Int, status: Int, data: Intent?): Boolean {
        if (code != request) return false
        val result = pending ?: return true
        val uri = data?.data
        if (status != Activity.RESULT_OK || uri == null) {
            pending = null
            result.success(null)
            return true
        }
        Thread {
            val image = try { thumbnail(activity.contentResolver, uri) } catch (_: Exception) { null }
            activity.runOnUiThread {
                pending = null
                if (!activity.isDestroyed) {
                    if (image == null) result.error("image", "Cannot read image", null)
                    else result.success(image)
                }
            }
        }.start()
        return true
    }

    private fun thumbnail(resolver: ContentResolver, uri: Uri): ByteArray {
        require(uri.scheme == ContentResolver.SCHEME_CONTENT)
        val decoded = if (Build.VERSION.SDK_INT >= 28) {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(resolver, uri)) { decoder, info, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                decoder.setTargetSampleSize(maxOf(1, maxOf(info.size.width, info.size.height) / 384))
            }
        } else {
            val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
            require(options.outWidth > 0 && options.outHeight > 0)
            options.inJustDecodeBounds = false
            // The decoder accepts 0 as 1, but the integer division below does not.
            options.inSampleSize = 1
            while (maxOf(options.outWidth, options.outHeight) / options.inSampleSize > 768) {
                options.inSampleSize *= 2
            }
            requireNotNull(resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) })
        }
        val square = ThumbnailUtils.extractThumbnail(decoded, 128, 128)
        return try {
            val bytes = ByteArrayOutputStream()
            check(square.compress(Bitmap.CompressFormat.JPEG, 85, bytes))
            bytes.toByteArray()
        } finally {
            if (square !== decoded) square.recycle()
            decoded.recycle()
        }
    }
}
