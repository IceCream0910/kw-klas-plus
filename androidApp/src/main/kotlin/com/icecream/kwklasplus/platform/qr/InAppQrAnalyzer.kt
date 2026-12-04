package com.icecream.kwklasplus.platform.qr

import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import com.google.zxing.BinaryBitmap
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.ReaderException
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader
import java.nio.ByteBuffer

internal class InAppQrAnalyzer(private val onScanned: (String) -> Unit) : ImageAnalysis.Analyzer {
    private val reader = InAppQrReader()

    override fun analyze(image: ImageProxy) {
        val value = image.use {
            val luma = it.planes[0]
            reader.decode(luma.buffer, luma.rowStride, it.width, it.height)
        }
        if (value != null) onScanned(value)
    }
}

internal class InAppQrReader {
    private val reader = QRCodeReader()
    private var pixels = ByteArray(0)

    fun decode(buffer: ByteBuffer, rowStride: Int, width: Int, height: Int): String? {
        if (pixels.size != width * height) pixels = ByteArray(width * height)
        val luma = buffer.duplicate()
        val start = luma.position()
        for (row in 0 until height) {
            luma.position(start + row * rowStride)
            luma.get(pixels, row * width, width)
        }
        val source = PlanarYUVLuminanceSource(pixels, width, height, 0, 0, width, height, false)
        return try {
            reader.decode(BinaryBitmap(HybridBinarizer(source))).text.takeUnless(String::isBlank)
        } catch (_: ReaderException) {
            null
        }
    }
}
