const GAMES = ["Memory", "XO", "Hangman", "Mastermind", "Connect 4", "Ludo", "Battleship", "ارسم وخمّن"];
const CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const FIREBASE_PROJECT = "yang-5bf53";
const FILESTACK_API_KEY = "A8DvOpiARQScPaA7ROD2sz";
let jwksCache = null;
let jwksExpiry = 0;

function json(data, status = 200) {
  return new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store", "access-control-allow-origin": "*", "access-control-allow-headers": "authorization,content-type", "access-control-allow-methods": "GET,POST,OPTIONS" } });
}
function fail(message, status = 400) { return json({ error: message }, status); }
function b64url(s) { return atob(s.replace(/-/g, "+").replace(/_/g, "/") + "=".repeat((4 - s.length % 4) % 4)); }
async function getKeys() {
  if (jwksCache && Date.now() < jwksExpiry) return jwksCache;
  const response = await fetch("https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com");
  if (!response.ok) throw new Error("Could not retrieve Firebase signing keys.");
  jwksCache = await response.json();
  jwksExpiry = Date.now() + 3600_000;
  return jwksCache;
}
async function authenticate(request) {
  const header = request.headers.get("authorization") || "";
  const token = header.startsWith("Bearer ") ? header.slice(7) : "";
  if (!token) throw new Error("Sign in first.");
  const parts = token.split(".");
  if (parts.length !== 3) throw new Error("Invalid login token.");
  const head = JSON.parse(b64url(parts[0]));
  const claims = JSON.parse(b64url(parts[1]));
  if (head.alg !== "RS256" || typeof head.kid !== "string") throw new Error("Invalid login token.");
  const keys = await getKeys();
  const jwk = keys.keys.find(k => k.kid === head.kid && k.kty === "RSA");
  if (!jwk) throw new Error("Invalid login signing key.");
  const key = await crypto.subtle.importKey("jwk", jwk, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]);
  const data = new TextEncoder().encode(parts[0] + "." + parts[1]);
  const signature = Uint8Array.from(b64url(parts[2]), c => c.charCodeAt(0));
  const valid = await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, signature, data);
  const now = Math.floor(Date.now() / 1000);
  if (!valid || claims.aud !== FIREBASE_PROJECT || claims.iss !== "https://securetoken.google.com/" + FIREBASE_PROJECT ||
      typeof claims.sub !== "string" || claims.sub.length > 128 || !claims.exp || claims.exp <= now || !claims.iat || claims.iat > now + 60 ||
      claims.auth_time > now + 60) throw new Error("Your login session is invalid. Sign in again.");
  return claims.sub;
}
const DRAW_WORDS = ["أسد","فيل","زرافة","قطة","كلب","حصان","أرنب","سلحفاة","تمساح","دلفين","فراشة","نحلة","عصفور","بطريق","قرد","دب","ثعلب","ذئب","جمل","بقرة","خروف","ديك","بطة","سمكة","قرش","أخطبوط","تفاحة","موزة","برتقالة","فراولة","بطيخ","عنب","مانجو","أناناس","جزر","خيار","طماطم","بطاطس","بيتزا","برجر","كشري","فول","طعمية","ملوخية","كنافة","بسبوسة","آيس كريم","كيك","ساندويتش","عصير","سيارة","أتوبيس","قطار","طائرة","سفينة","دراجة","موتوسيكل","تاكسي","مترو","صاروخ","بيت","مدرسة","مستشفى","مسجد","كنيسة","قلعة","برج","كوبري","شاطئ","جبل","هرم","حديقة","مكتبة","سينما","مطعم","قصر","كرسي","ترابيزة","سرير","مروحة","تليفزيون","موبايل","كمبيوتر","ساعة","نظارة","مفتاح","شنطة","حذاء","قبعة","مظلة","كتاب","قلم","كراسة","مصباح","مرآة","باب","شباك","سلم","ثلاجة","غسالة","فرشاة","ملعقة","شوكة","سكينة","كوب","طبق","زجاجة","كرة","مضرب","جيتار","بيانو","طبلة","ميكروفون","كاميرا","بالون","طائرة ورقية","شمعة","هدية","قلب","نجمة","قمر","شمس","سحابة","مطر","قوس قزح","بركان","شجرة","وردة","نخلة","صبار","فطر","مفتاح ربط","مطرقة","مقص","مسمار","سلمون","تمثال","روبوت","رائد فضاء","طبيب","مدرس","شرطي","طباخ","نجار","رسام","لاعب كرة","مصور","مزارع","صياد","ساحر","مهرج","ملك","أميرة","قرصان","رجل آلي","شبح","تنين","وحش","ساحرة","عروسة","دمية","رجل ثلج","بابا نويل","مومياء","فرعون","فارس","مظلي","غواص","حارس مرمى","حكم","مذيع","مغني","راقص","موسيقي","طيار","بحار","سائق","خباز","حلاق","مهندس","عامل بناء","بائع","سباك","كهربائي","حداد","خياط","رسالة","خريطة","كنز","صندوق","تاج","سيف","درع","درج","مصعد","نافورة","ساعة رملية","بوصلة","منظار","مركب شراعي","غواصة","مروحية","جرار","شاحنة","إشارة مرور","مقعد","بوابة","سياج","خيمة","مدفأة","مكيف","مكنسة","دلو","إبريق","قدر","مقلاة","فرن","ميكروويف","مصفاة","مبشرة","مبرد","مكعبات ثلج","قطار ملاهي","أرجوحة","زحليقة","دولاب","عجلة","سلة","شبكة","مرمى","ميدالية","كأس","صفارة","خوذة","قفاز","حزام","جورب","قميص","بنطلون","فستان","جاكيت","وشاح","خاتم","سوار","قلادة","قرط","مشط","منشفة","وسادة","بطانية","سجادة","ستارة","مزهرية","لوحة","فرشاة رسم","ألوان","طباشير","ممحاة","مسطرة","دباسة","آلة حاسبة","ظرف","طابع بريد","جواز سفر","تذكرة","جسر","نفق","رصيف","محطة","مطار","ميناء","ميدان","شارع","زقاق","صحراء","واحة","غابة","شلال","نهر","بحيرة","جزيرة","كهف","ثلج","رعد","برق","رياح","زلزال","قمر صناعي","مجرة","كوكب","مذنب","نجمة بحر","قنديل بحر","سلطعون","جمبري","حوت","فقمة","كنغر","كوالا","باندا","طاووس","بومة","ببغاء","نسر","حمامة","غراب","خفاش","عنكبوت","عقرب","دودة","حلزون","جرادة","صرصور","بعوضة","ذبابة","نملة","يرقة","ضفدع","سحلية","ثعبان","حمار وحشي","وحيد القرن","فرس النهر","غوريلا","شمبانزي","لاما","غزال","نعامة","طاووس","ديك رومي","بجعة","إوزة","كناري","هدهد","نقار الخشب","فلامنجو","دجاجة","ماعز","حمار","بغل","قنفذ","سنجاب","راكون","قضاعة","فقمة","أسطوانة","مكعب","هرم هندسي","دائرة","مثلث","مربع","مستطيل","قلب ورقي","سهم","علامة استفهام","علامة تعجب","رقم","حرف","إيموجي","وجه مبتسم","وجه حزين","وجه غاضب","يد","قدم","أنف","عين","أذن","فم","شعر","سن","عظمة","عضلة","رئة","قلب بشري","مخ","معدة","دماغ","قناع","تلسكوب","مجهر","ترمومتر","ميزان","حقنة","سماعة طبيب","عكاز","كرسي متحرك","سرير طبي","ضمادة","صندوق إسعافات","جرس","منبه","ريموت","سماعة","شاحن","بطارية","سلك","فأرة كمبيوتر","لوحة مفاتيح","شاشة","طابعة","سماعة رأس","يد تحكم","لعبة شطرنج","ورق لعب","نرد","دومينو","بازل","مكعب روبيك","مكعبات","ليجو","يويو","بلبل","طوق","زلاجة","لوح تزلج","حبل","شبشب","صندل","حقيبة ظهر","محفظة","عملة","ورقة نقدية","حصالة","خاتم مفاتيح","قفل","سلسلة","مفتاح سيارة","مرآة يد","مروحة سقف","مروحة يد","ساعة حائط","تقويم","مغناطيس","مشبك ورق","دبوس","شريط لاصق","غراء","علبة ألوان","حافظة أقلام","حقيبة مدرسة","جرس مدرسة","سبورة","طباشير ملون","كرة أرضية","مجسم ذرة","مجهر إلكتروني","نموذج صاروخ","علم","راية","ختم","وسام","شارة","مظروف","صندوق بريد","بريد","هاتف أرضي","هاتف قديم","قرص مضغوط","فلاش ميموري","قرص صلب","راوتر","طبق دش","هوائي","مصباح يدوي","كشاف","ولاعة","عود ثقاب","فانوس","مبخرة","سجادة صلاة","مسبحة","فانوس رمضان","هلال","مدفع","زينة","كعكة عيد","شمروخ ورقي","بالون هواء","طبل","دف","مزمار","ناي","عود","كمان","ساكسفون","أكورديون","آلة كاتبة","ماكينة خياطة","مكواة","نول","مقص أظافر","فرشاة أسنان","معجون أسنان","صابون","شامبو","زجاجة عطر","مشط شعر","مجفف شعر","مرطب","مرآة كبيرة","خزانة","دولاب ملابس","شماعة","حامل ملابس","حذاء رياضي","حذاء طويل","حذاء بكعب","حذاء طفل","ربطة عنق","حزام أمان","عجلة قيادة","دواسة","إطار سيارة","مقود دراجة","خوذة دراجة","لوحة سيارة","مفتاح ربط","مفك","كماشة","منشار","سلم خشب","دهان","فرشاة دهان","دلو دهان","طوبة","أسمنت","رمل","حصى","رافعة","ونش","جرافة","حفارة","خلاطة أسمنت","جرس باب","كاميرا مراقبة","قمرية","شرفة","سطح","مدخنة","مئذنة","قبة","عمود","تمثال الحرية","برج إيفل","أبو الهول","الكعبة","الكرة الأرضية","خريطة مصر","علم مصر","نهر النيل","الأهرامات","معبد","متحف","مسرح","استاد","ملعب","حمام سباحة","مركز تجاري","سوق","مخبز","صيدلية","محل ورد","محطة بنزين","موقف سيارات","ورشة","مصنع","مزرعة","حظيرة","إسطبل","قارب","لوح تجديف","مرساة","عوامة","سترة نجاة","شبكة صيد","سنارة","طُعم","دلو سمك","صدفة","لؤلؤة","مرجان","قوقعة","شاطئ رملي","مظلة شاطئ","كرسي شاطئ","دلو رمل","مجرفة","قلعة رملية","نظارة سباحة","زعانف","أنبوب غطس","لوح ركوب أمواج","طائرة شراعية","منطاد","بالون","مزلجة","زلاجة جليد","لوح ثلج","عصا هوكي","قرص هوكي","مضرب تنس","كرة تنس","كرة سلة","كرة طائرة","كرة يد","كرة قدم","حذاء كرة","شبكة تنس","مضمار","حارة سباق","خط نهاية","ساعة إيقاف","عداد خطوات","دراجة سباق","خوذة سباق","سيارة سباق","علم سباق","ميدالية ذهبية","ميدالية فضية","ميدالية برونزية","شعلة أولمبية","منصة تتويج","حبل قفز","أثقال","بساط رياضة","قفازات ملاكمة","كيس ملاكمة","حلبة","قوس وسهم","سهم","هدف","درع واقي","قناع تنكر","زي مهرج","قبعة ساحر","عصا سحرية","كتاب سحر","مرجل","مكنسة ساحرة","بلورة","مصباح سحري","بساط طائر","جني","فانوس سحري","تنين صغير","بيضة تنين","عش","ريشة","عظمة ديناصور","ديناصور","بركان صغير","حفريات","متحجرات","رجل كهف","رمح","فأس","ترس","خوذة فارس","حصان مجنح","حورية بحر","حورية","وحش بحري","كائن فضائي","طبق طائر","مركبة فضائية","رائد فضاء","بدلة فضاء","كوكب زحل","كوكب الأرض","قمر","شهاب","مذنب","مرصد","تلسكوب فضائي","محطة فضاء","قمر صناعي","روبوت صغير","ذراع آلية","طابعة ثلاثية الأبعاد","نظارة واقع افتراضي","نظارة واقع معزز","ساعة ذكية","سوار ذكي","طائرة بدون طيار","درون","سيارة كهربائية","شاحن سيارة","محطة شحن","لوح شمسي","توربين رياح","بطارية شمسية","مصباح LED","كابل","مقبس كهرباء","مفتاح كهرباء","قاطع كهرباء","عداد كهرباء","مولد","محول","مروحة كهربائية","سخان","غلاية","آلة قهوة","مطحنة قهوة","فنجان قهوة","كوب شاي","براد شاي","كنكة","دلة","تمر","بلح","عيش","رغيف","خبز","جبنة","بيض","لبن","زبادي","عسل","مربى","زبدة","أرز","مكرونة","شوربة","سلطة","ساندويتش","فطيرة","فطير مشلتت","محشي","ورق عنب","بطاطس مقلية","فشار","لب وسوداني","ذرة","كشري إسكندراني","سمبوسة","قطايف","زلابية","لقمة القاضي","مهلبية","أرز بلبن","جيلي","بسكويت","شوكولاتة","حلوى","مصاصة","علكة","كيس شيبسي","علبة عصير","زجاجة مياه","قارورة","طبق فاكهة","سلة خضار","سلة فاكهة","مطبخ","سفرة","مائدة","مفرش","مريلة","قفاز فرن","صينية","طاسة","حلة","غطاء حلة","لوح تقطيع","سكين مطبخ","فتاحة علب","فتاحة زجاجات","مصفاة شاي","ملعقة خشب","مغرفة","مبشرة جبن","عصارة","خلاط","كبة","محضر طعام","توستر","شواية","بوتاجاز","شفاط","حوض","صنبور","إسفنجة","سائل أطباق","سلة مهملات","كيس قمامة","مناديل","ورق مطبخ","لفة ورق","علبة مناديل","ممسحة","جاروف","فرشاة تنظيف","قفاز مطاط","منظف زجاج","معطر جو","سلة غسيل","مشبك غسيل","حبل غسيل","منشر","سلة مهملات","ممسحة أرضية","ممسحة زجاج","مغسلة","دش","بانيو","مرحاض","حامل مناشف","ستارة حمام","سجادة حمام","صنبور ماء","دش يدوي","سيفون","فرشاة مرحاض","مرآة حمام","خزانة حمام","سلة صابون","حامل فرشاة","كوب فرشاة","ميزان حمام","ساعة منبه","مصباح مكتب","مكتب","كرسي مكتب","رف كتب","درج مكتب","منظم أوراق","حافظة ملفات","ملف","ورقة","دفتر","مفكرة","مذكرة","مبراة","قلم رصاص","قلم حبر","قلم ماركر","قلم تلوين","ألوان خشب","ألوان شمع","ألوان مائية","لوحة رسم","حامل لوحة","فرشاة رسم","باليت ألوان","صلصال","عجينة لعب","ورق ملون","كرتون","ورق مقوى","مسدس شمع","خيط","إبرة","بكرة خيط","زر","سحّاب","قماش","متر قياس","شريط قياس","دبوس خياطة","كشتبان","مكوك","مقص قماش","ماكينة تطريز","كرة صوف","كروشيه","سنارة كروشيه","إطار تطريز","نظارة شمس","عدسة","عدسات لاصقة","علبة نظارة","حافظة موبايل","حامل موبايل","عصا سيلفي","حامل كاميرا","حامل ثلاثي","بطاقة ذاكرة","قارئ بطاقات","سماعة بلوتوث","ساعة رقمية","ساعة يد","ساعة جيب","سوار","خاتم","دبلة","حلق","سلسلة ذهب","سلسلة فضة","إسوارة","تاج أميرة","مشبك شعر","توكة","ربطة شعر","دبوس شعر","طرحة","حجاب","عباءة","جلباب","عباية","شبشب","حذاء","حقيبة يد","حقيبة سفر","حقيبة ظهر","عربة أطفال","لعبة أطفال","عربة تسوق","سلة تسوق","عربة يد","عربة إسعاف","سيارة إطفاء","سيارة شرطة","سيارة إسعاف","دراجة نارية","عربة جولف","عربة قطار","ترام","توك توك","ميكروباص","فان","جرار زراعي","حصادة","آلة زراعية","محراث","رشاش مياه","خرطوم","مرشة","بئر","دلو بئر","طاحونة هواء","طاحونة","مطحنة","منجل","فأس زراعي","مذراة","مجرفة زراعية","ساقية","قش","كومة تبن","بالون ماء","مسدس ماء","رشاش","مزلقة مائية","قارب مطاطي","عوامة بجعة","عوامة فلامنجو","مظلة","كرسي قابل للطي","طاولة تخييم","حقيبة نوم","مصباح تخييم","موقد تخييم","قارورة حرارية","ترمس","كوب حراري","حافظة طعام","صندوق تبريد","مبرد","مروحة صغيرة","مروحة USB","شاحن متنقل","كابل شحن","وصلة كهرباء","مشترك كهربائي","سلك تمديد","مقبس","مفتاح","قفل باب","سلسلة باب","جرس","مطرقة باب","مقبض باب","مقبض درج","مفصلة","مسمار","صامولة","وردة معدنية","مفتاح إنجليزي","مفتاح ألن","مفك صليبة","مفك عادي","ميزان ماء","ميزان حرارة","ميزان مطبخ","ميزان رقمي","ساعة حائط","ساعة رملية","بوصلة","خريطة كنز","منظار بحري","عدسة مكبرة","مغناطيس حدوة","بطاقة","بطاقة هوية","بطاقة ائتمان","رخصة قيادة","تذكرة قطار","تذكرة طيران","تذكرة سينما","جواز سفر","ختم جواز","حقيبة سفر","حامل جواز","وسادة سفر","قناع نوم","سدادة أذن","وسادة رقبة","عربة حقائب","حزام حقيبة","قفل حقيبة","ملصق سفر","دليل سياحي","كاميرا فورية","صورة فوتوغرافية","ألبوم صور","إطار صورة","لوحة زيتية","تمثال صغير","مجسم","تحفة","فازة","شمعدان","ثريا","أباجورة","سراج","فانوس","مصباح","شمعة معطرة","عود بخور","مبخرة","حامل شموع","طبق تقديم","صينية تقديم","وعاء","زبدية","برطمان","علبة","كرتونة","كيس ورق","كيس بلاستيك","سلة خوص","سلة مهملات","صندوق خشب","صندوق أدوات","صندوق مجوهرات","علبة هدايا","شريط هدايا","ورق تغليف","بطاقة تهنئة","كارت معايدة","ظرف رسالة","طابع","قلم خط","ريشة كتابة","حبر","محبرة","ختم شمع","شمعة","جرس صغير","خشخيشة","صفارة","بوق","مكبر صوت","مكبر صوت محمول","مضخم صوت","سماعة أذن","سماعة رأس","مايكروفون","حامل ميكروفون","جهاز تسجيل","مسجل كاسيت","راديو","تلفزيون قديم","ريموت كنترول","جهاز ألعاب","كونسول","يد تحكم","شاشة ألعاب","كرسي ألعاب","سماعة ألعاب","ماوس ألعاب","لوحة مفاتيح ألعاب","حاسوب محمول","حاسوب مكتبي","تابلت","قارئ إلكتروني","طابعة","ماسح ضوئي","فاكس","آلة تصوير","آلة حاسبة","بروجكتور","شاشة عرض","سبورة ذكية","قلم إلكتروني","لوح رسم رقمي","راوتر واي فاي","مودم","سيرفر","وحدة تخزين","فلاشة","قرص SSD","قرص HDD","مروحة تبريد","معالج","كارت شاشة","لوحة أم","ذاكرة RAM","كيسة كمبيوتر","مزود طاقة","سلك شبكة","موصل USB","محول HDMI","شاحن لاسلكي","سماعة ذكية","مساعد صوتي","كاميرا ويب","ميكروفون ويب","قلم ضوئي","ماسح باركود","قارئ بصمة","قفل ذكي","جرس ذكي","مصباح ذكي","مقبس ذكي","حساس حركة","حساس دخان","طفاية حريق","جرس إنذار","كاشف دخان","كاشف غاز","طفاية","خرطوم حريق","سلم طوارئ","علامة خروج","حقيبة إسعافات","ضمادة","لاصق طبي","كمامة","قفازات طبية","ترمومتر طبي","ميزان حرارة","جهاز ضغط","جهاز سكر","سماعة طبية","كرسي طبي","عكاز","مشاية","كرسي متحرك","سرير مستشفى","حامل محلول","زجاجة دواء","علبة دواء","شريط دواء","كبسولة","قرص","قطارة","زجاجة قطرة","بخاخ","قناع أكسجين","أسطوانة أكسجين","جهاز تنفس","كمامة أكسجين","سماعة أذن طبية","نظارة طبية","عدسة مكبرة","مقياس طول","متر","مسطرة","فرجار","منقلة","مثلث رسم","لوحة هندسية","آلة حاسبة علمية","كرة أرضية","مجسم كوكب","مجسم قمر","مجسم شمس","مجموعة شمسية","مجرة","ثقب أسود","نجم","كوكبة","تلسكوب","مرصد فلكي","رادار","هوائي","طبق استقبال","محطة أرصاد","مقياس مطر","مقياس رياح","دوارة رياح","مقياس حرارة","سحابة مطر","برق","رعد","قوس قزح","ثلج","ندفة ثلج","رجل ثلج","مزلجة","جبل جليد","نهر جليدي","قطب شمالي","دب قطبي","بطريق","فقمة","حوت قاتل","حوت أزرق","دب بني","دب باندا","ثعلب قطبي","ذئب قطبي","أيل","رنة","غزال","وعل","ماعز جبلي","نسر ذهبي","صقر","باز","بومة ثلجية","غراب","عقاب","لقلق","مالك الحزين","طائر النورس","بجعة","بط بري","إوز","طائر طنان","طائر الجنة","طائر شقراق","نحلة","خلية نحل","قرص عسل","دبور","يعسوب","صرصور","خنفساء","دعسوقة","يراعة","فراشة ملونة","شرنقة","دودة القز","عنكبوت","شبكة عنكبوت","عقرب","أم أربعة وأربعين","ألفية","نملة","نمل أبيض","جرادة","صرصور الليل","ذبابة منزلية","بعوضة","برغوث","قملة","قرادة","دودة أرض","حلزون","بزاقة","محار","صدفة","لؤلؤ","نجم بحر","قنفذ بحر","خيار البحر","مرجان","شعاب مرجانية","قنديل بحر","سمكة مهرج","سمكة ذهبية","سمكة قرش","سمكة أبو سيف","سمكة قراض","سمكة طائرة","فرس البحر","ثعبان البحر","أنقليس","سردين","تونة","سلمون","بلطي","قرموط","جمبري","كابوريا","جراد بحر","سلطعون","أخطبوط","حبار","حوت","دلفين","خنزير البحر","فقمة","أسد البحر","فيل البحر","سلحفاة بحرية","تمساح","قاطور","إغوانا","حرباء","وزغة","سحلية","ثعبان","كوبرا","أصلة","أفعى","أبو بريص","ضفدع","علجوم","سمندر","سلمندر مائي","سحلية مائية","تنين كومودو","سحلية شوكية","سلحفاة برية","سلحفاة مائية","حمار وحشي","زرافة","فيل أفريقي","فيل آسيوي","وحيد القرن","فرس النهر","أسد","نمر","فهد","جاكوار","وشق","قط بري","قطة منزلية","كلب","ذئب","ثعلب","ابن آوى","ضبع","دب","باندا","كوالا","كنغر","والابي","ومبت","شيطان تسمانيا","خلد","قنفذ","سنجاب","سنجاب طائر","جرذ","فأر","هامستر","خنزير غينيا","أرنب","أرنب بري","قندس","قضاعة","راكون","ظربان","كسلان","آكل النمل","مدرع","خفاش","ليمور","قرد","غوريلا","شمبانزي","إنسان الغاب","بابون","مكاك","قرد صغير","جمل","لاما","ألبكة","حصان","حمار","بغل","حمار وحشي","بقرة","ثور","جاموس","خروف","ماعز","كبش","تيس","خنزير","كلب البحر","دجاجة","ديك","كتكوت","بطة","إوزة","بجعة","ديك رومي","سمان","حمامة","يمامة","عصفور","كناري","ببغاء","طاووس","نعامة","إيمو","كاسواري","بطريق","نسر","صقر","باز","عقاب","بومة","غراب","حدأة","لقلق","مالك الحزين","فلامنجو","نورس","سنونو","هدهد","نقار الخشب","طائر طنان","عقعق","أبو منجل","كركي","بلشون","طائر الجنة","دجاجة الماء","ديك الماء","طائر الشمس","طائر القطرس","طائر الفرقاط","طائر الغاق","طائر البجع","بجع","بط بري","إوز بري","دجاج بري","تدرج","حجل","طائر السمان","قبرة","بلبل","شحرور","زرزور","دوري","غراب أسود","غراب أبيض","بومة","صقر","شاهين","عقاب","نسر","حدأة","باشق","مرزة","رخمة","لقلق أبيض","لقلق أسود","أبو قردان","أبو فصادة","أبو الحناء","أبو زريق","أبو الحن","أبو منجل","أبو ملعقة","أبو مركوب","طائر أبو قرن","طائر الطوقان","ببغاء مكاو","كوكاتو","بادجي","كوكتيل","روز","حسون","زيبرا","كناري","بلبل","عندليب","هدهد","رفراف","صياد السمك","خطاف","سنونو","سمامة","نحام","فلامنجو","بجع","نورس","خرشنة","قطرس","بطريق إمبراطور","بطريق ملكي","بطريق أديلي","طائر البطريق الصغير","طائر الدودو","طائر الفيل","طائر الموا","طائر الكيوي","طائر الكاسواري","طائر الإيمو","طائر الرية","طائر الحبارى","طائر الكركي","طائر اللقلق","طائر أبو منجل","طائر أبو ملعقة","طائر أبو مركوب","طائر أبو قرن","طائر الطوقان","طائر الجنة","طائر الطنان","طائر الشمس","طائر القطرس","طائر الفرقاط","طائر الغاق","طائر البجع","طائر الغراب","طائر العقعق","طائر الزرزور","طائر الشحرور","طائر الدوري","طائر القبرة","طائر البلبل","طائر العندليب","طائر الرفراف","طائر صياد السمك","طائر الخطاف","طائر السمامة","طائر النحام","طائر النورس","طائر الخرشنة","طائر القطرس","طائر البفن"];
function pickDrawingWords() { return shuffle([...new Set(DRAW_WORDS)]).slice(0,3); }
function randomInt(max) { const a = new Uint32Array(1); crypto.getRandomValues(a); return a[0] % max; }
function code() { return Array.from({length:6}, () => CODE_CHARS[randomInt(CODE_CHARS.length)]).join(""); }
function shuffle(a) { a=[...a]; for(let i=a.length-1;i>0;i--){const j=randomInt(i+1);[a[i],a[j]]=[a[j],a[i]];} return a; }
function validateImages(value) {
  if (!Array.isArray(value) || value.length < 2 || value.length > 12) throw new Error("Choose between 2 and 12 Memory images.");
  const urls = value.map(v => {
    let u; try { u = new URL(v); } catch { throw new Error("Invalid Memory image URL."); }
    if (u.protocol !== "https:" || u.hostname !== "res.cloudinary.com" || !/^\/[^/]+\/image\/upload\//.test(u.pathname)) throw new Error("Memory images must be hosted on Cloudinary.");
    return u.toString();
  });
  if (new Set(urls).size !== urls.length) throw new Error("Choose different images.");
  return urls;
}
function initial(game, uid, images) {
  const secret = {};
  let state = { winner: "" };
  if (game === "XO") state.board = Array(9).fill("");
  if (game === "Connect 4") state.board = Array(42).fill("");
  if (game === "Ludo") state = { tokens: { [uid]: [-1,-1,-1,-1] }, dice: 0, lastRoll: 0, winner: "" };
  if (game === "Battleship") { secret.fleets = {}; state = { phase: "setup", ready: {}, shots: {}, winner: "" }; }
  if (game === "ارسم وخمّن") { state = { phase:"choose", drawer:uid, strokes:[], scores:{}, round:1, winner:"" }; secret.options = { [uid]: pickDrawingWords() }; }
  if (game === "Memory") {
    secret.deck = shuffle(Array.from({length:images.length}, (_,i)=>[i,i]).flat());
    state = { imageUrls:images, open:[], matched:[], revealed:{}, scores:{[uid]:0}, winner:"", mismatchAt:0 };
  }
  if (game === "Hangman" || game === "Mastermind") {
    secret.choices = {};
    state = { phase:"setup", ready:{}, guesses:{}, winner:"" };
  }
  return { state, secret };
}
function xoWinner(b) {
  const lines=[[0,1,2],[3,4,5],[6,7,8],[0,3,6],[1,4,7],[2,5,8],[0,4,8],[2,4,6]];
  for(const [a,c,d] of lines) if(b[a] && b[a]===b[c] && b[c]===b[d]) return b[a];
  return b.every(Boolean) ? "Draw" : "";
}
function connectWinner(b,row,col,mark) {
  for(const [dr,dc] of [[0,1],[1,0],[1,1],[1,-1]]) {
    let count=1;
    for(const sign of [-1,1]) { let r=row+dr*sign,c=col+dc*sign; while(r>=0&&r<6&&c>=0&&c<7&&b[r*7+c]===mark){count++;r+=dr*sign;c+=dc*sign;} }
    if(count>=4) return mark;
  }
  return b.every(Boolean) ? "Draw" : "";
}
async function roomFor(db, roomCode) {
  return await db.prepare("SELECT * FROM rooms WHERE code=?").bind(roomCode).first();
}
function cleanName(value) { return typeof value === "string" ? value.trim().slice(0, 20) || "Player" : "Player"; }
function publicRoom(row, uid) {
  const players = JSON.parse(row.players);
  const state = JSON.parse(row.public_state);
  if (!players[uid]) throw new Error("You are not a member of this room.");
  if (row.game === "Memory" && state.mismatchAt && Date.now() - state.mismatchAt >= 1100) {
    for (const index of state.open || []) delete state.revealed[String(index)];
    state.open = []; state.mismatchAt = 0;
  }
  if (row.game === "Battleship") {
    const secret = JSON.parse(row.private_state);
    state.myShots = state.shots?.[uid] || [];
    state.myReady = !!secret.fleets?.[uid];
    state.myChoice = state.myReady;
  }
  if (row.game === "ارسم وخمّن") { const secret = JSON.parse(row.private_state); state.myOptions = secret.options?.[uid] || []; state.isDrawer = state.drawer === uid; state.myWord = state.drawer === uid ? (secret.word || "") : ""; }
  if (row.game === "Ludo") {
    const other = Object.keys(players).find(p => p !== uid);
    state.myTokens = state.tokens?.[uid] || [-1,-1,-1,-1];
    state.opponentTokens = state.tokens?.[other] || [-1,-1,-1,-1];
  }
  if (row.game === "Hangman" || row.game === "Mastermind") {
    const secret = JSON.parse(row.private_state);
    const other = Object.keys(players).find(p => p !== uid);
    state.myChoice = !!secret.choices?.[uid];
    state.myGuesses = state.guesses?.[uid] || [];
    state.opponentGuesses = state.guesses?.[other] || [];
    if (row.game === "Hangman") {
      const target = secret.choices?.[other] || "";
      const letters = state.myGuesses.map(g => g.value);
      state.masked = target ? [...target].map(c => letters.includes(c) ? c : "_").join("") : "_____";
      state.guessed = letters;
      state.wrong = state.myGuesses.filter(g => !g.hit).length;
      if (state.winner) state.answer = target;
    }
    state.guesses = state.myGuesses;
  }
  return { game:row.game, players, turn:row.turn, status:row.status, publicState:state };
}
async function createRoom(request, env, uid) {
  const body = await request.json();
  const game = body.game;
  if (!GAMES.includes(game)) return fail("Unknown game.");
  const images = game === "Memory" ? validateImages(body.imageUrls) : [];
  await env.DB.prepare("DELETE FROM rooms WHERE created_at < ?").bind(Date.now() - 24 * 60 * 60 * 1000).run();
  const {state,secret} = initial(game,uid,images);
  state.names = { [uid]: cleanName(body.name) };
  for(let i=0;i<8;i++) {
    const c=code(), now=Date.now();
    try {
      await env.DB.prepare("INSERT INTO rooms (code,game,players,turn,status,public_state,private_state,created_at,updated_at,version) VALUES (?,?,?,?,?,?,?,?,?,0)")
        .bind(c,game,JSON.stringify({[uid]:"Player 1"}),uid,"waiting",JSON.stringify(state),JSON.stringify(secret),now,now).run();
      return json({code:c});
    } catch(e) {
      if (i===7) throw e;
    }
  }
  return fail("Could not create a room.",500);
}
async function joinRoom(roomCode, env, uid, request) {
  const body = await request.json().catch(() => ({}));
  if (!/^[A-HJ-NP-Z2-9]{6}$/.test(roomCode)) return fail("Invalid room code.");
  const row=await roomFor(env.DB,roomCode);
  if(!row) return fail("Room not found.",404);
  const players=JSON.parse(row.players);
  if(players[uid]) return json({code:roomCode});
  if(row.status!=="waiting" || Object.keys(players).length!==1) return fail("Room is full or already started.",409);
  players[uid]="Player 2";
  const state = JSON.parse(row.public_state);
  state.names ||= {};
  state.names[uid] = cleanName(body.name);
  const result=await env.DB.prepare("UPDATE rooms SET players=?,public_state=?,status='playing',updated_at=?,version=version+1 WHERE code=? AND status='waiting' AND version=?")
    .bind(JSON.stringify(players),JSON.stringify(state),Date.now(),roomCode,row.version).run();
  if(!result.meta.changes) return fail("Room changed. Please try again.",409);
  return json({code:roomCode});
}
async function expireDrawingRound(row, env) {
  if (row.game !== "ارسم وخمّن") return row;
  const state = JSON.parse(row.public_state);
  const deadline = Number(state.deadline || 0);
  if (state.phase !== "draw" || !deadline || Date.now() < deadline) return row;
  const players = JSON.parse(row.players);
  const nextDrawer = Object.keys(players).find(id => id !== state.drawer);
  if (!nextDrawer) return row;
  const secret = JSON.parse(row.private_state);
  state.phase = "choose";
  state.drawer = nextDrawer;
  state.round = (state.round || 1) + 1;
  state.lastRoundResult = "انتهى الوقت";
  state.lastGuess = null;
  state.deadline = 0;
  state.strokes = [];
  secret.word = "";
  secret.options = { [nextDrawer]: pickDrawingWords() };
  const result = await env.DB.prepare("UPDATE rooms SET public_state=?,private_state=?,turn=?,updated_at=?,version=version+1 WHERE code=? AND version=?")
    .bind(JSON.stringify(state), JSON.stringify(secret), nextDrawer, Date.now(), row.code, row.version).run();
  return result.meta.changes ? await roomFor(env.DB, row.code) : await roomFor(env.DB, row.code);
}
async function submitMove(roomCode, request, env, uid) {
  const body=await request.json(), action=body.action, value=body.value;
  let row=await roomFor(env.DB,roomCode);
  if(!row) return fail("Room not found.",404);
  row=await expireDrawingRound(row,env) || row;
  const players=JSON.parse(row.players);
  if(!players[uid] || row.status!=="playing") return fail("You are not an active player.",403);
  if(row.turn!==uid && !(["Hangman","Mastermind","Battleship"].includes(row.game) && JSON.parse(row.public_state).phase==="setup") && !(row.game==="ارسم وخمّن" && JSON.parse(row.public_state).phase==="draw" && JSON.parse(row.public_state).drawer!==uid)) return fail("It is not your turn.",409);
  const state=JSON.parse(row.public_state), secret=JSON.parse(row.private_state);
  const other=Object.keys(players).find(p=>p!==uid);
  let nextTurn=other, finished=false;
  const reject=(m)=>{throw new Error(m);};
  if(gameIs(row.game,"XO")) {
    const i=value;
    if(action!=="place"||!Number.isInteger(i)||i<0||i>8||state.winner) reject("Invalid square.");
    if(state.board[i]!=="") reject("That square is occupied.");
    state.board[i]=players[uid]==="Player 1"?"X":"O";
    const outcome=xoWinner(state.board); state.winner=outcome==="X"?"Player 1":outcome==="O"?"Player 2":outcome; finished=!!state.winner;
  } else if(row.game==="Connect 4") {
    const col=value;
    if(action!=="drop"||!Number.isInteger(col)||col<0||col>6||state.winner) reject("Invalid column.");
    let r=-1; for(let x=5;x>=0;x--) if(state.board[x*7+col]===""){r=x;break;}
    if(r<0) reject("That column is full.");
    const mark=players[uid]==="Player 1"?"X":"O";
    state.board[r*7+col]=mark; const outcome=connectWinner(state.board,r,col,mark); state.winner=outcome==="X"?"Player 1":outcome==="O"?"Player 2":outcome; finished=!!state.winner;
  } else if(row.game==="Hangman" || row.game==="Mastermind") {
    if (state.winner) reject("Game finished.");
    secret.choices ||= {};
    if (state.phase === "setup") {
      if (action !== "secret" || secret.choices[uid]) reject("Choice already locked.");
      if (row.game === "Hangman" ? (typeof value !== "string" || !/^[A-Z]{5}$/.test(value)) :
          (typeof value !== "string" || !/^[0-5]{4}$/.test(value))) reject("Invalid secret.");
      secret.choices[uid] = value;
      state.ready[uid] = true;
      if (secret.choices[other]) { state.phase = "guess"; nextTurn = Object.keys(players).find(p=>players[p]==="Player 1"); }
      else nextTurn = uid;
    } else {
      const target = secret.choices[other];
      if (!target) reject("Waiting for opponent.");
      const guesses = state.guesses[uid] ||= [];
      if (row.game === "Hangman") {
        if (action !== "letter" || typeof value !== "string" || !/^[A-Z]$/.test(value) || guesses.some(g=>g.value===value)) reject("Invalid letter.");
        guesses.push({value,hit:target.includes(value)});
        const letters = guesses.map(g=>g.value);
        if ([...target].every(c=>letters.includes(c))) state.winner = players[uid];
        else if (guesses.filter(g=>!g.hit).length >= 6) state.winner = players[other];
      } else {
        if (action !== "guess" || typeof value !== "string" || !/^[0-5]{4}$/.test(value)) reject("Invalid colors.");
        let exact=0,misplaced=0; const remaining=Array(6).fill(0);
        [...target].forEach((c,i)=>{if(c===value[i]) exact++; else remaining[Number(c)]++;});
        [...value].forEach((c,i)=>{if(c!==target[i] && remaining[Number(c)]>0){misplaced++;remaining[Number(c)]--;}});
        guesses.push({value,exact,misplaced});
        if (exact===4) state.winner=players[uid];
      }
      finished=!!state.winner;
    }
  } else if(row.game==="Ludo") {
    state.tokens[uid] ||= [-1,-1,-1,-1]; state.tokens[other] ||= [-1,-1,-1,-1];
    const start=players[uid]==="Player 1"?0:26, enemyStart=players[other]==="Player 1"?0:26;
    const safe=new Set([0,8,13,21,26,34,39,47]);
    if(state.winner) reject("Game finished.");
    if(action==="roll") {
      if(state.dice!==0) reject("Move a token before rolling again.");
      state.dice=randomInt(6)+1; state.lastRoll=state.dice; nextTurn=uid;
      if(!state.tokens[uid].some(p=>p===-1?state.dice===6:p<57&&p+state.dice<=57)){state.dice=0;nextTurn=other;}
    } else if(action==="token") {
      const i=value, positions=state.tokens[uid];
      if(state.dice<1||!Number.isInteger(i)||i<0||i>3) reject("Roll the dice first.");
      if(positions[i]===-1&&state.dice!==6) reject("You need a six to bring a token out.");
      if(positions[i]>=57) reject("That token has finished.");
      const next=positions[i]===-1?0:positions[i]+state.dice;
      if(next>57) reject("You need an exact roll to finish.");
      positions[i]=next;
      if(next<52){const landed=(start+next)%52;if(!safe.has(landed)){state.tokens[other]=state.tokens[other].map(p=>p>=0&&p<52&&(enemyStart+p)%52===landed?-1:p);}}
      state.dice=0;state.winner=positions.every(p=>p===57)?players[uid]:"";finished=!!state.winner;
      nextTurn=finished||state.lastRoll===6?uid:other;
    } else reject("Invalid Ludo move.");
  } else if(row.game==="Battleship") {
    secret.fleets ||= {};
    if(state.winner) reject("Game finished.");
    if(state.phase==="setup") {
      if(action!=="fleet"||secret.fleets[uid]||!Array.isArray(value)||value.length!==5) reject("Place all five ships before confirming.");
      const lengths=[5,4,3,2,2],occupied=new Set(),ships=[];
      for(let n=0;n<5;n++){
        const cells=value[n],len=lengths[n];
        if(!Array.isArray(cells)||cells.length!==len||cells.some(c=>!Number.isInteger(c)||c<0||c>=64||occupied.has(c))) reject("Invalid ship placement.");
        const rows=cells.map(c=>Math.floor(c/8)),cols=cells.map(c=>c%8);
        const sameRow=rows.every(x=>x===rows[0]),sameCol=cols.every(x=>x===cols[0]);
        const sorted=[...cells].sort((x,y)=>x-y);
        const straight=sameRow?sorted.every((x,i)=>i===0||x===sorted[i-1]+1):sameCol?sorted.every((x,i)=>i===0||x===sorted[i-1]+8):false;
        if(!straight) reject("Ships must be straight and contiguous.");
        cells.forEach(c=>occupied.add(c));ships.push(...cells);
      }
      secret.fleets[uid]=ships;state.ready[uid]=true;
      if(secret.fleets[other]){state.phase="battle";nextTurn=Object.keys(players).find(p=>players[p]==="Player 1");}
      else nextTurn=uid;
    } else {
      if(action!=="shot" || !Number.isInteger(value) || value<0 || value>=64) reject("Invalid target.");
      const shots=state.shots[uid] ||= [];
      if(shots.some(x=>x.i===value)) reject("You already fired there.");
      const hit=secret.fleets[other].includes(value); shots.push({i:value,hit});
      if(secret.fleets[other].every(cell=>shots.some(x=>x.i===cell && x.hit))) state.winner=players[uid];
      finished=!!state.winner; nextTurn=finished?uid:other;
    }
  } else if(row.game==="ارسم وخمّن") {
    if(state.winner) reject("Game finished.");
    if(action==="choose") {
      if(state.phase!=="choose" || state.drawer!==uid || !secret.options?.[uid]?.includes(value)) reject("Invalid word choice.");
      secret.word=value; state.phase="draw"; state.strokes=[]; state.deadline=Date.now()+60000; state.lastGuess=null; state.lastRoundResult=""; nextTurn=uid;
    } else if(action==="stroke") {
      if(state.phase!=="draw" || state.drawer!==uid || !Array.isArray(value) || value.length>120) reject("Drawing is not available.");
      const points=value.map(p=>({x:Math.max(0,Math.min(1,Number(p.x))),y:Math.max(0,Math.min(1,Number(p.y))),c:["pink","purple","white","yellow","blue","green"].includes(p.c)?p.c:"white",w:Math.max(2,Math.min(14,Number(p.w)||4))}));
      if(points.some(p=>!Number.isFinite(p.x)||!Number.isFinite(p.y))) reject("Invalid drawing.");
      if(points.length) state.strokes.push(points);
      if(state.strokes.length>1000) state.strokes=state.strokes.slice(-1000);
      nextTurn=uid;
    } else if(action==="clear") {
      if(state.phase!=="draw" || state.drawer!==uid) reject("Only the drawer can clear.");
      state.strokes=[]; nextTurn=uid;
    } else if(action==="guess") {
      if(state.phase!=="draw" || state.drawer===uid || typeof value!=="string" || value.trim().length>40) reject("Guess is not available.");
      const norm=x=>x.toLowerCase().replace(/[ًٌٍَُِّْـٰ]/g,"").replace(/[أإآ]/g,"ا").replace(/ى/g,"ي").replace(/ة/g,"ه").replace(/[^ء-ي]/g,"");
      if(norm(value) && norm(value)===norm(secret.word||"")) {
        state.scores[uid]=(state.scores[uid]||0)+1;
        if(state.scores[uid]>=5) {
          state.winner=players[uid]; state.phase="finished"; state.deadline=0;
          state.lastRoundWinner=players[uid]; state.lastRoundResult="وصلت إلى ٥ نقاط وفزت بالجيم!";
          state.lastGuess=null; secret.word=""; state.strokes=[]; finished=true; nextTurn=uid;
        } else {
          state.lastRoundWinner=players[uid]; state.lastRoundResult="إجابة صحيحة!"; state.phase="choose"; state.drawer=uid; state.round++;
          state.deadline=0; state.lastGuess=null; secret.word=""; secret.options={[uid]:pickDrawingWords()};
          state.strokes=[]; nextTurn=uid;
        }
      } else { state.lastGuess={player:uid,correct:false,at:Date.now()}; nextTurn=state.drawer; }
    } else reject("Invalid drawing action.");
  } else if(row.game==="Memory") {
    const card=value, deck=secret.deck;
    if(action!=="flip"||!Number.isInteger(card)||card<0||card>=deck.length||state.winner) reject("Invalid card.");
    if(state.mismatchAt && Date.now()-state.mismatchAt>=1100){
      for(const index of state.open || []) delete state.revealed[String(index)];
      state.open=[];state.mismatchAt=0;
    }
    if(state.matched.includes(card)) reject("That card is already matched.");
    if(state.open.includes(card)) reject("That card is already open.");
    if(state.open.length===2) reject("Wait for the cards to reset.");
    state.open.push(card); state.revealed[String(card)]=deck[card];
    if(state.open.length===2) {
      if(deck[state.open[0]]===deck[state.open[1]]) {
        state.matched=[...state.matched,...state.open]; state.open=[]; state.mismatchAt=0;
        state.scores[uid]=(state.scores[uid]||0)+1; nextTurn=uid;
      } else {
        state.mismatchAt=Date.now(); nextTurn=other;
      }
    } else nextTurn=uid;
    if(state.matched.length===deck.length) {
      const playerOne=Object.keys(players).find(p=>players[p]==="Player 1");
      const playerTwo=Object.keys(players).find(p=>players[p]==="Player 2");
      const scoreOne=state.scores[playerOne]||0, scoreTwo=state.scores[playerTwo]||0;
      state.winner=scoreOne===scoreTwo?"Draw":scoreOne>scoreTwo?"Player 1":"Player 2";
    } else state.winner="";
    finished=!!state.winner;
  } else reject("Unsupported game.");
  const now=Date.now();
  const result=await env.DB.prepare("UPDATE rooms SET public_state=?,private_state=?,turn=?,status=?,updated_at=?,version=version+1 WHERE code=? AND version=?")
    .bind(JSON.stringify(state),JSON.stringify(secret),finished?uid:nextTurn,finished?"finished":"playing",now,roomCode,row.version).run();
  if(!result.meta.changes) return fail("The room changed. Refresh and try again.",409);
  return json({ok:true});
}

async function signFilestackPolicy(env, policy) {
  if (!env.FILESTACK_APP_SECRET) {
    throw new Error("Filestack is not fully configured on the server.");
  }
  const encoded = btoa(JSON.stringify(policy))
    .replace(/=/g, "").replace(/\+/g, "-").replace(/\//g, "_");
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(env.FILESTACK_APP_SECRET),
    { name: "HMAC", hash: "SHA-256" }, false, ["sign"]
  );
  const digest = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(encoded)));
  const signature = Array.from(digest, b => b.toString(16).padStart(2, "0")).join("");
  return { policy: encoded, signature };
}
async function ensureMusicTable(db) {
  await db.prepare("CREATE TABLE IF NOT EXISTS music_tracks (id INTEGER PRIMARY KEY AUTOINCREMENT, handle TEXT NOT NULL UNIQUE, title TEXT NOT NULL, filename TEXT NOT NULL, mimetype TEXT NOT NULL, size INTEGER NOT NULL, uploaded_by TEXT NOT NULL, created_at INTEGER NOT NULL)").run();
}
async function listMusic(env) {
  await ensureMusicTable(env.DB);
  const { results } = await env.DB.prepare("SELECT id,handle,title,filename,mimetype,size,created_at FROM music_tracks ORDER BY created_at ASC, id ASC").all();
  const tracks = [];
  for (const track of results || []) {
    const signed = await signFilestackPolicy(env, {
      expiry: Math.floor(Date.now() / 1000) + 3600,
      call: ["read"],
      handle: track.handle
    });
    tracks.push({
      id: track.id, title: track.title, filename: track.filename,
      mimetype: track.mimetype, size: track.size, createdAt: track.created_at,
      url: "https://cdn.filestackcontent.com/security=p:" + signed.policy + ",s:" + signed.signature + "/" + track.handle
    });
  }
  return json({ tracks });
}
async function musicUploadPolicy(env) {
  const signed = await signFilestackPolicy(env, {
    expiry: Math.floor(Date.now() / 1000) + 300,
    call: ["pick", "store"],
    maxSize: 20 * 1024 * 1024
  });
  return json({ apiKey: FILESTACK_API_KEY, ...signed });
}
async function uploadMusic(request, env, uid, url) {
  await ensureMusicTable(env.DB);
  const filename = (url.searchParams.get("filename") || "").slice(0, 180);
  const title = (url.searchParams.get("title") || filename).trim().slice(0, 80);
  const mimetype = (request.headers.get("content-type") || "application/octet-stream").slice(0, 100);
  const bytes = await request.arrayBuffer();
  if (!filename || !title || !bytes.byteLength || bytes.byteLength > 20 * 1024 * 1024) {
    return fail("Invalid audio file or file size.", 400);
  }
  const signed = await signFilestackPolicy(env, {
    expiry: Math.floor(Date.now() / 1000) + 300,
    call: ["store"],
    maxSize: 20 * 1024 * 1024
  });
  const params = new URLSearchParams({
    key: FILESTACK_API_KEY,
    policy: signed.policy,
    signature: signed.signature,
    filename,
    mimetype
  });
  const response = await fetch("https://www.filestackapi.com/api/store/S3?" + params.toString(), {
    method: "POST",
    headers: { "Content-Type": mimetype },
    body: bytes
  });
  if (!response.ok) return fail("Filestack upload failed (" + response.status + ").", 502);
  const responseText = await response.text();
  let uploaded;
  try {
    uploaded = JSON.parse(responseText);
  } catch (_) {
    const contentType = response.headers.get("content-type") || "unknown";
    const diagnostic = responseText.replace(/\\s+/g, " ").slice(0, 300);
    return fail("Filestack returned a non-JSON response. Content-Type: " + contentType + ". Response: " + diagnostic, 502);
  }
  const returnedUrl = typeof uploaded.url === "string" ? uploaded.url : null;
  const handle = typeof uploaded.handle === "string" ? uploaded.handle :
    (returnedUrl ? new URL(returnedUrl).pathname.split("/").filter(Boolean).pop() : null);
  if (!handle || !/^[A-Za-z0-9_-]{10,80}$/.test(handle)) return fail("Filestack did not return a valid file handle.", 502);
  try {
    await env.DB.prepare("INSERT INTO music_tracks (handle,title,filename,mimetype,size,uploaded_by,created_at) VALUES (?,?,?,?,?,?,?)")
      .bind(handle, title, filename, uploaded.mimetype || mimetype, Number(uploaded.size) || bytes.byteLength, uid, Date.now()).run();
  } catch (_) {
    return fail("This song is already in the library.", 409);
  }
  return json({ ok: true, handle });
}
async function registerMusic(request, env, uid) {
  await ensureMusicTable(env.DB);
  const body = await request.json();
  const handle = typeof body.handle === "string" ? body.handle : "";
  const title = typeof body.title === "string" ? body.title.trim().slice(0, 80) : "";
  const filename = typeof body.filename === "string" ? body.filename.slice(0, 180) : "";
  const mimetype = typeof body.mimetype === "string" ? body.mimetype.slice(0, 100) : "";
  const size = Number(body.size);
  if (!/^[A-Za-z0-9_-]{10,80}$/.test(handle) || !title || !filename ||
      !Number.isInteger(size) || size < 1 || size > 20 * 1024 * 1024 ||
      !(mimetype.startsWith("audio/") || /\.(mp3|m4a|aac|wav|ogg|flac)$/i.test(filename))) {
    return fail("Invalid audio file details.");
  }
  try {
    await env.DB.prepare("INSERT INTO music_tracks (handle,title,filename,mimetype,size,uploaded_by,created_at) VALUES (?,?,?,?,?,?,?)")
      .bind(handle,title,filename,mimetype,size,uid,Date.now()).run();
  } catch (_) {
    return fail("This song is already in the library.",409);
  }
  return json({ ok: true });
}
async function deleteMusic(trackId, env) {
  await ensureMusicTable(env.DB);
  const track = await env.DB.prepare("SELECT id,handle FROM music_tracks WHERE id=?").bind(trackId).first();
  if (!track) return fail("Song not found.",404);
  const signed = await signFilestackPolicy(env, {
    expiry: Math.floor(Date.now() / 1000) + 120,
    call: ["remove"],
    handle: track.handle
  });
  const params = new URLSearchParams({
    key: FILESTACK_API_KEY, policy: signed.policy, signature: signed.signature
  });
  const response = await fetch("https://www.filestackapi.com/api/file/" + track.handle + "?" + params.toString(), { method: "DELETE" });
  if (!response.ok) {
    const details = (await response.text()).replace(/\\s+/g, " ").slice(0, 500);
    return fail("Filestack delete failed (" + response.status + "): " + (details || "No response details."), 502);
  }
  await env.DB.prepare("DELETE FROM music_tracks WHERE id=?").bind(trackId).run();
  return json({ ok: true });
}


async function roomMusic(roomCode, request, env, uid) {
  await ensureMusicTable(env.DB);
  const row = await roomFor(env.DB, roomCode);
  if (!row) return fail("Room not found.", 404);
  const players = JSON.parse(row.players);
  if (!players[uid]) return fail("You are not a member of this room.", 403);
  const body = await request.json().catch(() => ({}));
  const state = JSON.parse(row.public_state);
  const now = Date.now();
  let musicState = state.music && typeof state.music === "object" ? state.music : null;
  const action = body.action;

  if (action === "ensure") {
    if (!musicState || !musicState.trackId) {
      const first = await env.DB.prepare("SELECT id FROM music_tracks ORDER BY created_at ASC, id ASC LIMIT 1").first();
      if (!first) return json({ music: null });
      musicState = { trackId: first.id, status: "playing", positionMs: 0, startedAt: now, revision: 1, updatedBy: uid };
    } else {
      return json({ music: musicState });
    }
  } else {
    if (!musicState) return fail("Music has not started yet.", 409);
    if (action === "play" || action === "resume") {
      const trackId = Number(body.trackId || musicState.trackId);
      const track = await env.DB.prepare("SELECT id FROM music_tracks WHERE id=?").bind(trackId).first();
      if (!track) return fail("Song not found.", 404);
      const positionMs = action === "resume"
        ? Math.max(0, Number(musicState.positionMs) || 0)
        : Math.max(0, Number(body.positionMs) || 0);
      musicState = { ...musicState, trackId, status: "playing", positionMs, startedAt: now, revision: (musicState.revision || 0) + 1, updatedBy: uid };
    } else if (action === "pause") {
      const positionMs = musicState.status === "playing" ? Math.max(0, (Number(musicState.positionMs) || 0) + now - (Number(musicState.startedAt) || now)) : Math.max(0, Number(musicState.positionMs) || 0);
      musicState = { ...musicState, status: "paused", positionMs, startedAt: null, revision: (musicState.revision || 0) + 1, updatedBy: uid };
    } else if (action === "next" || action === "previous") {
      const { results } = await env.DB.prepare("SELECT id FROM music_tracks ORDER BY created_at ASC, id ASC").all();
      const ids = (results || []).map(track => track.id);
      if (!ids.length) return fail("No songs in the library.", 404);
      const currentIndex = ids.indexOf(Number(musicState.trackId));
      const baseIndex = currentIndex < 0 ? 0 : currentIndex;
      const offset = action === "next" ? 1 : -1;
      const nextIndex = (baseIndex + offset + ids.length) % ids.length;
      musicState = { ...musicState, trackId: ids[nextIndex], status: "playing", positionMs: 0, startedAt: now, revision: (musicState.revision || 0) + 1, updatedBy: uid };
    } else if (action === "seek") {
      const positionMs = Math.max(0, Math.min(24 * 60 * 60 * 1000, Number(body.positionMs) || 0));
      musicState = { ...musicState, positionMs, startedAt: musicState.status === "playing" ? now : null, revision: (musicState.revision || 0) + 1, updatedBy: uid };
    } else {
      return fail("Invalid music action.");
    }
  }

  state.music = musicState;
  const result = await env.DB.prepare("UPDATE rooms SET public_state=?,updated_at=?,version=version+1 WHERE code=? AND version=?")
    .bind(JSON.stringify(state), now, roomCode, row.version).run();
  if (!result.meta.changes) return fail("Room changed. Please retry.", 409);
  return json({ music: musicState });
}

async function handle(request, env) {
  if(request.method==="OPTIONS") return new Response(null,{status:204,headers:{"access-control-allow-origin":"*","access-control-allow-headers":"authorization,content-type","access-control-allow-methods":"GET,POST,OPTIONS"}});
  let uid;
  try { uid=await authenticate(request); } catch(e) { return fail(e.message||"Unauthorized.",401); }
  const url=new URL(request.url), path=url.pathname.replace(/\/+$/,"");
  try {
    if(request.method==="GET"&&path==="/music") return await listMusic(env);
    if(request.method==="POST"&&path==="/music/upload") return await uploadMusic(request,env,uid,url);
    if(request.method==="POST"&&path==="/music/policy") return await musicUploadPolicy(env);
    if(request.method==="POST"&&path==="/music") return await registerMusic(request,env,uid);
    let musicMatch=path.match(/^\/music\/(\d+)\/delete$/);
    if(request.method==="POST"&&musicMatch) return await deleteMusic(Number(musicMatch[1]),env);
    let roomMusicMatch=path.match(/^\/rooms\/([A-HJ-NP-Z2-9]{6})\/music$/);
    if(request.method==="POST"&&roomMusicMatch) return await roomMusic(roomMusicMatch[1],request,env,uid);
    if(request.method==="POST"&&path==="/rooms") return await createRoom(request,env,uid);
    let match=path.match(/^\/rooms\/([A-HJ-NP-Z2-9]{6})$/);
    if(request.method==="GET"&&match) {
      let row=await roomFor(env.DB,match[1]);
      if(!row) return fail("Room not found.",404);
      if(!JSON.parse(row.players)[uid]) return fail("You are not a member of this room.",403);
      row=await expireDrawingRound(row,env) || row;
      try { return json({room:publicRoom(row,uid)}); } catch(e) { return fail(e.message,403); }
    }
    match=path.match(/^\/rooms\/([A-HJ-NP-Z2-9]{6})\/join$/);
    if(request.method==="POST"&&match) return await joinRoom(match[1],env,uid,request);
    match=path.match(/^\/rooms\/([A-HJ-NP-Z2-9]{6})\/move$/);
    if(request.method==="POST"&&match) return await submitMove(match[1],request,env,uid);
    return fail("Not found.",404);
  } catch(e) { return fail(e.message||"Server error.",400); }
}
function gameIs(game, expected) { return game===expected; }
export default { fetch:handle };
