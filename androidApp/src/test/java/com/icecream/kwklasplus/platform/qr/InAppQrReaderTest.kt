package com.icecream.kwklasplus.platform.qr

import com.google.zxing.BarcodeFormat
import com.google.zxing.MultiFormatWriter
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.nio.ByteBuffer

class InAppQrReaderTest {
    @Test
    fun readsQrFromCameraPlaneWithPaddedRows() {
        val code = "KLASPLUS-DEMO-ATTENDANCE"
        val matrix = MultiFormatWriter().encode(code, BarcodeFormat.QR_CODE, 160, 120)
        val rowStride = matrix.width + 16
        val luma = ByteArray(rowStride * (matrix.height - 1) + matrix.width) { 255.toByte() }
        for (row in 0 until matrix.height) {
            for (column in 0 until matrix.width) {
                if (matrix[column, row]) luma[row * rowStride + column] = 0
            }
        }

        assertEquals(
            code,
            InAppQrReader().decode(ByteBuffer.wrap(luma), rowStride, matrix.width, matrix.height),
        )
    }

    @Test
    fun ignoresNonQrBarcodes() {
        val matrix = MultiFormatWriter().encode("12345678", BarcodeFormat.CODE_128, 160, 120)
        val luma = ByteArray(matrix.width * matrix.height) { index ->
            if (matrix[index % matrix.width, index / matrix.width]) 0 else 255.toByte()
        }

        assertNull(
            InAppQrReader().decode(ByteBuffer.wrap(luma), matrix.width, matrix.width, matrix.height),
        )
    }
}
