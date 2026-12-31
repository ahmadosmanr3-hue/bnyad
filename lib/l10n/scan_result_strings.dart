class ScanResultStrings {
  ScanResultStrings(this.lang);
  final String lang;
  String tr(String en, String ar, String ku) => lang == 'ar'
      ? ar
      : ['ku', 'ckb'].contains(lang)
      ? ku
      : en;
  String get title => tr('Your scan', 'نتيجة المسح', 'ئەنجامی سکانەکە');
  String get mealName => tr('Meal name', 'اسم الوجبة', 'ناوی ژەم');
  String get estimate => tr(
    'Calories are an estimate. Check the food and the amount.',
    'السعرات تقديرية. تحقق من الطعام والكمية.',
    'کالۆرییەکان خەمڵێنراون. خواردن و بڕەکە بپشکنە.',
  );
  String get hidden => tr(
    'Hidden ingredients, cooking oil and allergens cannot be seen in a photo.',
    'لا يمكن رؤية المكونات المخفية أو زيت الطهي أو مسببات الحساسية في الصورة.',
    'پێکهاتە شاراوەکان، ڕۆنی لێنان و هۆکارەکانی هەستیاری لە وێنەدا نابینرێن.',
  );
  String get foods => tr('Foods', 'الأطعمة', 'خواردنەکان');
  String get notCounted => tr(
    'Not counted yet · tap to add',
    'غير محسوبة بعد · اضغط للإضافة',
    'هێشتا نەژمێردراون · بۆ زیادکردن پەنجە بنێ',
  );
  String get partial => tr(
    'Some foods in the photo are not counted.',
    'بعض الأطعمة في الصورة غير محسوبة.',
    'هەندێک خواردنی ناو وێنەکە نەژمێردراون.',
  );
  String get addAmounts => tr(
    'Tap a food to add its amount',
    'اضغط على الطعام لإضافة كميته',
    'پەنجە بنێ بە خواردنەکەدا بۆ نووسینی بڕەکەی',
  );
  String get addAmount => tr('Add amount', 'أضف الكمية', 'بڕەکە بنووسە');
  String get amountNeeded => tr(
    'Add the amount to see the calories.',
    'أضف الكمية لرؤية السعرات.',
    'بڕەکە بنووسە بۆ بینینی کالۆرییەکان.',
  );
  String get eaten => tr('How much did you eat?', 'كم أكلت؟', 'چەندت خوارد؟');
  String get details => tr('Details', 'التفاصيل', 'وردەکاری');
  String get seen =>
      tr('Seen in the photo', 'يظهر في الصورة', 'لە وێنەکەدا دیارە');
  String get duplicate => tr(
    'This food is already in the list.',
    'هذا الطعام موجود في القائمة.',
    'ئەم خواردنە پێشتر لە لیستەکەدایە.',
  );
  String get choose => tr('Choose food', 'اختر الطعام', 'خواردن هەڵبژێرە');
  String get add => tr(
    'Add a food or drink',
    'إضافة طعام أو مشروب',
    'خواردن یان خواردنەوە زیاد بکە',
  );
  String get simulated => tr(
    'SIMULATED AI · test data. This is a scripted example, not a reading of your photo.',
    'ذكاء اصطناعي محاكى · بيانات اختبار. هذا مثال مُعد مسبقاً وليس قراءة لصورتك.',
    'زیرەکی دەستکردی لاساییکراوە · داتای تاقیکردنەوە. ئەمە نموونەیەکی ئامادەکراوە، نەک خوێندنەوەی وێنەکەت.',
  );
  String get change => tr('Change food', 'تغيير الطعام', 'خواردن بگۆڕە');
  String get changeShort => tr('Change', 'تغيير', 'گۆڕین');
  String get remove => tr('Remove', 'إزالة', 'لابردن');
  String get apply => tr('Apply portion', 'تطبيق الحصة', 'پشکەکە جێبەجێ بکە');
  String get search =>
      tr('Search for the food', 'ابحث عن الطعام', 'بەدوای خواردنەکەدا بگەڕێ');
  String get possible =>
      tr('Is it one of these?', 'هل هو أحد هذه؟', 'ئایا یەکێکە لەمانە؟');
  String get empty => tr(
    'Choose the food to see its calories.',
    'اختر الطعام لرؤية سعراته.',
    'خواردنەکە هەڵبژێرە بۆ بینینی کالۆرییەکانی.',
  );
  String get noMatches => tr(
    'No verified match. Try another name or preparation. Nothing has been logged.',
    'لا توجد مطابقة موثقة. جرّب اسماً أو تحضيراً آخر. لم يتم تسجيل شيء.',
    'هیچ هاوتایەکی پشتڕاستکراوە نەدۆزرایەوە. ناو یان شێوازێکی تر تاقی بکەوە. هیچ تۆمار نەکراوە.',
  );
  String get pending => tr(
    'Choose the right food',
    'اختر الطعام الصحيح',
    'خواردنە دروستەکە هەڵبژێرە',
  );
  String get log =>
      tr('Confirm and Log', 'تأكيد وتسجيل', 'پشتڕاستکردنەوە و تۆمارکردن');
  String get calories => tr('Calories', 'السعرات', 'کالۆری');
  String get protein => tr('Protein', 'بروتين', 'پرۆتین');
  String get carbs => tr('Carbs', 'كربوهيدرات', 'کاربۆهایدرات');
  String get fat => tr('Fat', 'دهون', 'چەوری');
  String get failed => tr(
    'Could not save. Check your connection and try again.',
    'تعذر الحفظ. تحقق من الاتصال وحاول مجدداً.',
    'تۆمار نەکرا. پەیوەندییەکەت بپشکنە و دووبارە هەوڵ بدەوە.',
  );
  String get invalid => tr(
    'Check the amounts. The limit is 2500 g and 5000 mL.',
    'تحقق من الكميات. الحد 2500 غ و5000 مل.',
    'بڕەکان بپشکنە. سنوورەکە ٢٥٠٠ گرام و ٥٠٠٠ ملە.',
  );
  String get cancel => tr('Cancel', 'إلغاء', 'پاشگەزبوونەوە');
}
