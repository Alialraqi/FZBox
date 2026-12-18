import Foundation
import SwiftUI

enum AppLang: String, CaseIterable, Identifiable {
    case ar, en
    var id: String { rawValue }
    var name: String { self == .ar ? "العربية" : "English" }
    var direction: LayoutDirection { self == .ar ? .rightToLeft : .leftToRight }
    static var saved: AppLang {
        AppLang(rawValue: UserDefaults.standard.string(forKey: "appLang") ?? "ar") ?? .ar
    }
}

enum L {
    static func t(_ key: String) -> String {
        guard let pair = strings[key] else { return key }
        return AppLang.saved == .ar ? pair.ar : pair.en
    }

    private static let strings: [String: (ar: String, en: String)] = [
        "home": ("الرئيسية", "Home"),
        "search": ("بحث", "Search"),
        "downloads": ("التنزيلات", "Downloads"),
        "settings": ("الإعدادات", "Settings"),
        "search_hint": ("ابحث عن فيلم أو مسلسل", "Search movies or series"),
        "search_empty": ("ابحث عن فيلم أو مسلسل", "Search for a movie or series"),
        "no_results": ("لا توجد نتائج", "No results"),
        "search_error": ("تعذر البحث، حاول مرة ثانية", "Search failed, try again"),
        "continue_watching": ("أكمل المشاهدة", "Continue watching"),
        "resume_title": ("متابعة المشاهدة", "Resume watching"),
        "resume_from": ("أكمل من", "Continue from"),
        "resume_yes": ("أكمل", "Continue"),
        "resume_no": ("لاحقاً", "Later"),
        "start_over": ("من البداية", "From the start"),
        "play": ("تشغيل", "Play"),
        "episode": ("الحلقة", "Episode"),
        "season": ("الموسم", "Season"),
        "synopsis": ("القصة", "Synopsis"),
        "categories": ("التصنيفات", "Categories"),
        "cast": ("الممثلون", "Cast"),
        "quality": ("الجودة", "Quality"),
        "subtitles": ("الترجمة", "Subtitles"),
        "subtitles_off": ("بدون ترجمة", "Off"),
        "download": ("تنزيل", "Download"),
        "downloading": ("جاري التنزيل", "Downloading"),
        "downloaded": ("تم التنزيل", "Downloaded"),
        "delete": ("حذف", "Delete"),
        "no_downloads": ("لا توجد تنزيلات", "No downloads"),
        "hls_unsupported": ("هذا النوع من الروابط لا يمكن تنزيله حالياً", "This stream type can't be downloaded yet"),
        "no_streams": ("لا توجد روابط تشغيل", "No playable streams"),
        "load_error": ("تعذر تحميل المحتوى", "Failed to load content"),
        "language": ("اللغة", "Language"),
        "about": ("حول التطبيق", "About"),
        "version": ("الإصدار", "Version"),
        "developer": ("المطور", "Developer"),
        "follow_tiktok": ("تابعني على تيك توك", "Follow me on TikTok"),
        "clear_history": ("مسح سجل المشاهدة", "Clear watch history"),
        "most_watched": ("الأكثر مشاهدة", "Most watched"),
        "latest_movies": ("أحدث الأفلام", "Latest movies"),
        "latest_series": ("أحدث المسلسلات", "Latest series"),
        "popular_movies": ("أكثر الأفلام مشاهدة", "Most watched movies"),
        "popular_series": ("أكثر المسلسلات مشاهدة", "Most watched series"),
        "close": ("إغلاق", "Close"),
        "appearance": ("المظهر", "Appearance"),
        "accent_color": ("لون التطبيق", "Accent color"),
        "bg_color": ("الخلفية", "Background"),
        "bg_dark": ("داكن", "Dark"),
        "bg_amoled": ("أسود كامل", "AMOLED black"),
        "bg_midnight": ("أزرق ليلي", "Midnight blue"),
        "font_design": ("نوع الخط", "Font style"),
        "font_standard": ("عادي", "Standard"),
        "font_rounded": ("دائري", "Rounded"),
        "font_serif": ("سيريف", "Serif"),
        "font_mono": ("ثابت العرض", "Monospaced"),
        "font_size": ("حجم الخط", "Font size"),
        "size_normal": ("عادي", "Normal"),
        "size_larger": ("كبير", "Large"),
        "size_largest": ("كبير جداً", "Extra large"),
        "follow": ("متابعة", "Follow"),
        "following": ("متابَع", "Following"),
        "followed_list": ("المسلسلات المتابعة", "Followed series"),
        "no_follows": ("لا توجد مسلسلات متابعة", "No followed series"),
        "unfollow": ("إلغاء المتابعة", "Unfollow"),
        "new_episode_body": ("صدرت حلقة جديدة", "A new episode is out"),
        "next_up": ("الحلقة التالية", "Up next"),
        "play_now": ("تشغيل الآن", "Play now"),
        "paused": ("متوقف مؤقتاً", "Paused"),
        "storage_used": ("المساحة المستخدمة", "Storage used"),
        "downloaded_files": ("الملفات المحفوظة", "Saved files"),
        "offline": ("لا يوجد اتصال بالإنترنت", "No internet connection"),
        "download_failed": ("فشل التنزيل", "Download failed"),
        "download_episode": ("تنزيل الحلقة", "Download episode"),
        "playback": ("التشغيل", "Playback"),
        "resume_toggle": ("إكمال المشاهدة", "Resume watching"),
        "quality_pref": ("الجودة المفضلة", "Preferred quality"),
        "auto_quality": ("تلقائي (الأعلى)", "Auto (highest)"),
        "subs_auto": ("عرض الترجمة تلقائياً", "Show subtitles automatically"),
        "subs_size": ("حجم الترجمة", "Subtitle size"),
        "size_small": ("صغير", "Small"),
        "size_medium": ("متوسط", "Medium"),
        "size_large": ("كبير", "Large"),
        "fill_fullscreen": ("ملء الشاشة بالكامل (بدون أسود)", "Fill screen in fullscreen (no black bars)"),
        "see_all": ("عرض الكل", "See all"),
        "retry": ("إعادة المحاولة", "Retry"),
        "home_failed": ("تعذر تحميل الصفحة الرئيسية", "Failed to load home"),
        "cancel": ("إلغاء", "Cancel"),
        "confirm_clear": ("هل تريد مسح سجل المشاهدة؟", "Clear your watch history?"),
    ]
}
