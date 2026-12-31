# FilmCraft Pro (iOS) — بواجهة Adobe Premiere Pro الأصلية

تطبيق مونتاج فيديو أصلي للآيفون والآيباد (**iOS 16+**) مستوحى من مشروع [storytold/filmcraft](https://github.com/storytold/filmcraft)، مبني بـ **Swift / SwiftUI / AVFoundation / CoreImage / Metal** بتصميم **Adobe Premiere Pro** الأصلي الكامل، مع بناء تلقائي لملف **`.ipa`** عبر **GitHub Actions**.

---

## المميزات الأساسية

- **واجهة Adobe Premiere Pro الأصلية الكاملة:**
  - ثيم الاستوديو الداكن الأصلي (`#161616` / `#1D1D1D` / `#232323`) مع حدود التركيز الزرقاء (`#2D8CEB`) وتايمكود SMPTE السماوي (`00:00:00:00`).
  - الشريط العلوي الكامل: أوضاع **Import | Edit | Export** ومساحات العمل **Assembly | Editing | Color | Effects | Audio | Captions**.
  - **Source Monitor** لتحديد نقاط الدخول والخروج (**Mark In / Mark Out**) وإدراج المقاطع (**Insert / Overwrite**) مباشرة في التايملاين.
  - **Program Monitor** بمعاينة فيديو حية عبر `AVPlayerLayer` مع **Safe Margins** وتحكم فريم بفريم وحفظ لقطة كصورة.
  - **شريط الأدوات العمودي (Tools Strip):** Selection (`V`)، Track Select (`A`)، Ripple (`B`)، Rolling (`N`)، Rate Stretch (`R`)، Razor (`C`)، Slip (`Y`)، Pen (`P`)، Hand (`H`)، Type (`T`).
  - **تايملاين متعدد المسارات (`V1–V3` و `A1–A3`):** رؤوس مسارات أصلية (Target, Lock, Eye, Mute `M`, Solo `S`, Mic لتسجيل التعليق الصوتي)، سحب المقاطع، التشذيب من الحواف، والقص بأداة الموس (Razor) بدقة، مع عرض المصغرات وموجات الصوت (**Waveforms**) ومقياس الصوت الاستيريو الحي (**Stereo dB Meter**).
  - **Effect Controls:** تحكم كامل بالحركة (Position X/Y, Scale, Rotation, Opacity)، سرعة المقطع (Speed 25%–400%)، ومستوى الصوت.
  - **Lumetri Color + RGB Scope:** فلاتر لونية حقيقية عبر `CoreImage` / `Metal` (LUTs، Temperature، Tint، Exposure، Contrast، Highlights، Shadows، Saturation، Vibrance، Sharpen، Blur، Vignette).
  - **Effects & Transitions:** انتقالات **Cross Dissolve / Dip to Black / Dip to White** وعناوين **Essential Graphics / Lower Thirds**.
  - **تصدير فيديو حقيقي (Export):** تصدير عتادي بـ `AVAssetExportSession` بصيغة **H.264 (.mp4)** أو **HEVC H.265 (.mov)** بدقات حتى **4K** و **9:16** مع حفظ مباشر في ألبوم الصور أو المشاركة.

---

## طريقة الحصول على ملف `.ipa` وتثبيته على الآيفون

1. ارفع هذا المجلد إلى مستودع على **GitHub** (أو شغّل Workflow من تبويب **Actions**).
2. سيعمل **GitHub Actions (`macos-15`)** تلقائياً ويجمع التطبيق بـ Xcode ثم ينتج ملف **`FilmCraftPro.ipa`**.
3. حمّل **`FilmCraftPro.ipa`** من:
   - صفحة **Releases** (`latest-ipa`)، أو
   - تبويب **Actions → Build FilmCraft Pro iOS IPA → Artifacts**.
4. ثبّت ملف `.ipa` على الآيفون باستخدام أي أداة تثبيت معتادة:
   - **TrollStore** (تثبيت دائم بدون توقيع)
   - **AltStore / SideStore / Sideloadly / ESign / Scarlet**

---

## البناء المحلي على جهاز Mac (اختياري)

```bash
brew install xcodegen
xcodegen generate
open FilmCraftPro.xcodeproj
```
