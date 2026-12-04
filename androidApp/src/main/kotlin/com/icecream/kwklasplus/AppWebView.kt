package com.icecream.kwklasplus

import android.content.Context
import android.util.AttributeSet
import android.view.HapticFeedbackConstants
import android.webkit.WebView

open class AppWebView(
    context: Context,
    attrs: AttributeSet? = null,
    defStyleAttr: Int = android.R.attr.webViewStyle,
) : WebView(context, attrs, defStyleAttr) {
    override fun performHapticFeedback(feedbackConstant: Int, flags: Int): Boolean {
        if (feedbackConstant == HapticFeedbackConstants.LONG_PRESS) return false
        return super.performHapticFeedback(feedbackConstant, flags)
    }
}
