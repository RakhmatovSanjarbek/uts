import 'dart:convert';
import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import 'package:uts_api_mobile/fcm_service.dart';
import 'package:uts_api_mobile/firebase_options.dart';
import 'package:uts_api_mobile/uts_icons.dart';

const _utsGreen = Color(0xFF0A5C45);
const _utsGreenSoft = Color(0xFF008D64);
const _utsBackground = Color(0xFFF8F9FA);
const _utsMuted = Color(0xFF9E9E9E);
const _utsText = Color(0xFF0B1210);
const _utsCardShadow = Color(0x140A5C45);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kDebugMode) {
    HttpOverrides.global = _DebugHttpOverrides();
  }
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    await FcmService.instance.initialize();
  } catch (e) {
    debugPrint('Firebase init: $e');
  }
  runApp(const UtsApp());
}

Future<void> _syncFcmTokenToServer(ApiClient api) async {
  if (!api.isLoggedIn) return;
  final token = await FcmService.instance.getToken();
  if (token == null || token.isEmpty) return;
  try {
    await api.patch(
      '/api/auth/update-fcm-token/',
      body: {'fcm_token': token},
      auth: true,
    );
  } catch (e) {
    debugPrint('FCM token sync: $e');
  }
}

class _DebugHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.badCertificateCallback = (cert, host, port) {
      return host == '46.8.176.172' ||
          host == '10.0.2.2' ||
          host == '127.0.0.1' ||
          host == 'localhost';
    };
    return client;
  }
}

final appLanguage = ValueNotifier<String>('uz');
final ballDisplayNotifier = ValueNotifier<String>('U-0');

String tr(String key) {
  final lang = appLanguage.value;
  final translation = _translations[key];
  if (translation == null) return key;
  return translation[lang] ?? translation['uz'] ?? key;
}

String _translateStatus(String rawStatus) {
  final statusNorm = rawStatus.toLowerCase().trim();
  if (statusNorm == 'yo\'lda' || statusNorm == 'in_transit' || statusNorm.contains('yo\'l')) {
    return tr('status_in_transit');
  }
  if (statusNorm == 'punktda' || statusNorm == 'arrived' || statusNorm.contains('punkt')) {
    return tr('status_at_point');
  }
  if (statusNorm.contains('topshirildi') || statusNorm.contains('delivered')) {
    if (statusNorm.contains('uzpost') || statusNorm.contains('post')) {
      return '${tr('status_delivered')} (uzpost)';
    }
    if (statusNorm.contains('yandex')) {
      return '${tr('status_delivered')} (yandex)';
    }
    return tr('status_delivered');
  }
  if (statusNorm == 'faol') {
    return tr('status_active');
  }
  if (statusNorm == 'rad etilgan' || statusNorm == 'rejected') {
    return tr('status_rejected');
  }
  if (statusNorm == 'kutilmoqda' || statusNorm == 'pending') {
    return tr('status_pending');
  }
  return rawStatus;
}

final Map<String, Map<String, String>> _translations = {
  // Navigation tabs
  'nav_home': {'uz': 'Asosiy', 'ru': 'Главная'},
  'nav_cargo': {'uz': 'Cargo', 'ru': 'Грузы'},
  'nav_help': {'uz': 'Yordam', 'ru': 'Помощь'},
  'nav_profile': {'uz': 'Profil', 'ru': 'Профиль'},

  // Home Header
  'id_number': {'uz': 'ID raqam', 'ru': 'ID номер'},
  'status_curator': {'uz': 'Kurator', 'ru': 'Партнёр'},
  'status_active': {'uz': 'Faol', 'ru': 'Активен'},
  'status_pending': {'uz': 'Kutilmoqda', 'ru': 'Ожидание'},
  'status_rejected': {'uz': 'Rad etilgan', 'ru': 'Отклонен'},

  // Home Features
  'feat_prohibited': {'uz': 'Taqiqlangan\nbuyumlar', 'ru': 'Запрещенные\nтовары'},
  'feat_calc': {'uz': 'Kalkulyator\n(tovar)', 'ru': 'Калькулятор\n(товары)'},
  'feat_schedule': {'uz': 'Reyslar\ntaqvimi', 'ru': 'Расписание\nрейсов'},

  // Home sections & buttons
  'my_orders': {'uz': 'Mening buyurtmalarim', 'ru': 'Мои заказы'},
  'no_packages_at_pickup': {'uz': 'Hozirda topshirish punktida yukingiz mavjud emas.', 'ru': 'В настоящее время в пункте выдачи нет ваших грузов.'},
  'points': {'uz': 'Ball', 'ru': 'Баллы'},
  'video_tutorials': {'uz': 'Video darsliklar', 'ru': 'Видеоуроки'},
  'video_open_error': {'uz': 'Videoni ochib bo\'lmadi', 'ru': 'Не удалось открыть видео'},
  'video_file_label': {'uz': 'Yuklangan video', 'ru': 'Загруженное видео'},
  'video_youtube_label': {'uz': 'YouTube', 'ru': 'YouTube'},
  'warehouse_addresses': {'uz': 'Omborlar', 'ru': 'Склады'},
  'prices': {'uz': 'Narxlar', 'ru': 'Цены'},
  'partnership': {'uz': 'Hamkorlik', 'ru': 'Партнёрство'},
  'about_company': {'uz': 'Kompaniya haqida', 'ru': 'О компании'},
  'contacts': {'uz': 'Kontaktlar', 'ru': 'Контакты'},
  'login_to_view_orders': {'uz': 'Buyurtmalarni ko\'rish uchun tizimga kiring', 'ru': 'Войдите в систему для просмотра заказов'},

  // Cargo Screen
  'filter_all': {'uz': 'Barchasi', 'ru': 'Все'},
  'filter_transit': {'uz': 'Yo\'lda', 'ru': 'В пути'},
  'filter_at_point': {'uz': 'Punktda', 'ru': 'В пункте'},
  'filter_delivered': {'uz': 'Olib ketilgan', 'ru': 'Получено'},
  'cargo_search_hint': {'uz': 'Trek kod bo\'yicha qidirish...', 'ru': 'Поиск по трек-коду...'},
  'no_cargos_found': {'uz': 'Hozircha yuklar topilmadi', 'ru': 'Грузы пока не найдены'},
  'no_matching_cargos': {'uz': 'Mos keluvchi yuklar topilmadi', 'ru': 'Совпадающие грузы не найдены'},
  'status_in_transit': {'uz': 'Yo\'lda', 'ru': 'В пути'},
  'status_at_point': {'uz': 'Punktda', 'ru': 'В пункте'},
  'status_delivered': {'uz': 'Topshirildi', 'ru': 'Выдано'},

  // Help Screen
  'help_title': {'uz': 'Yordam', 'ru': 'Поддержка'},
  'write_message_hint': {'uz': 'Xabar yozing', 'ru': 'Напишите сообщение'},
  'send_btn': {'uz': 'Yuborish', 'ru': 'Отправить'},

  // Profile Screen
  'personal_info': {'uz': 'Shaxsiy ma\'lumotlar', 'ru': 'Личные данные'},
  'profile_id': {'uz': 'ID:', 'ru': 'ID:'},
  'profile_pnfl': {'uz': 'JSHSHIR:', 'ru': 'ПИНФЛ:'},
  'profile_name': {'uz': 'To\'liq ism:', 'ru': 'ФИО:'},
  'profile_passport': {'uz': 'Passport:', 'ru': 'Паспорт:'},
  'profile_birthdate': {'uz': 'Tug\'ilgan sana:', 'ru': 'Дата рождения:'},
  'profile_phone': {'uz': 'Telefon:', 'ru': 'Телефон:'},
  'profile_provided': {'uz': 'TAQDIM_ETILGAN', 'ru': 'ПРЕДОСТАВЛЕН'},
  'profile_not_provided': {'uz': 'Kiritilmagan', 'ru': 'Не указано'},
  'notifications': {'uz': 'Bildirishnomalar', 'ru': 'Уведомления'},
  'notifications_enabled': {'uz': 'Bildirishnomalar yoqildi', 'ru': 'Уведомления включены'},
  'notifications_disabled': {'uz': 'Bildirishnomalar o\'chirildi', 'ru': 'Уведомления выключены'},
  'notifications_denied': {
    'uz': 'Telefon sozlamalaridan bildirishnomalarga ruxsat bering',
    'ru': 'Разрешите уведомления в настройках телефона',
  },
  'app_language': {'uz': 'Ilova tili', 'ru': 'Язык приложения'},
  'extra_passport': {'uz': 'Qo\'shimcha pasport', 'ru': 'Дополнительный паспорт'},
  'attached_passports_count': {'uz': 'Biriktirilgan pasportlar', 'ru': 'Прикреплено паспортов'},
  'privacy_policy': {'uz': 'Maxfiylik siyosati', 'ru': 'Политика конфиденциальности'},
  'privacy_policy_subtitle': {'uz': 'Shaxsiy ma\'lumotlar qanday saqlanishi', 'ru': 'Как хранятся личные данные'},
  'faq_title_short': {'uz': 'FAQ', 'ru': 'FAQ'},
  'faq_title': {'uz': 'Ko\'p beriladigan savollar', 'ru': 'Часто задаваемые вопросы'},
  'logout': {'uz': 'Profildan chiqish', 'ru': 'Выйти из профиля'},
  'logout_subtitle': {'uz': 'Akkountdan chiqish', 'ru': 'Выйти из аккаунта'},

  // Additional Passports Screen
  'add_passport_title': {'uz': 'Qo\'shimcha pasportlar', 'ru': 'Дополнительные паспорта'},
  'add_passport_btn': {'uz': 'Pasport qo\'shish', 'ru': 'Добавить паспорт'},
  'no_passports_yet': {'uz': 'Siz hali qo\'shimcha pasport kiritmagansiz', 'ru': 'Вы еще не добавили дополнительный паспорт'},
  'passport_front': {'uz': 'Pasport oldi tomoni', 'ru': 'Лицевая сторона паспорта'},
  'passport_back': {'uz': 'Pasport orqa tomoni', 'ru': 'Обратная сторона паспорта'},

  // Add Passport Form
  'enter_passport_series': {'uz': 'AA 1234567', 'ru': 'AA 1234567'},
  'enter_pnfl': {'uz': 'JSHSHIR', 'ru': 'ПИНФЛ'},
  'enter_first_name': {'uz': 'Ism', 'ru': 'Имя'},
  'enter_last_name': {'uz': 'Familiya', 'ru': 'Фамилия'},
  'enter_birthdate': {'uz': 'KK/OO/YYYY', 'ru': 'ДД/ММ/ГГГГ'},
  'upload_passport_copy_title': {'uz': 'Passport nusxasini yuklang', 'ru': 'Загрузите копию паспорта'},
  'save_btn': {'uz': 'Saqlash', 'ru': 'Сохранить'},

  // calculator
  'calc_title': {'uz': 'Kalkulyator', 'ru': 'Калькулятор'},
  'calc_weight_hint': {'uz': 'Vazn (kg)', 'ru': 'Вес (кг)'},
  'calc_price_hint': {'uz': 'Narxi (USD)', 'ru': 'Цена (USD)'},
  'calc_calculate': {'uz': 'Hisoblash', 'ru': 'Рассчитать'},
  'calc_result': {'uz': 'Natija', 'ru': 'Результат'},

  // Partner / About / Contacts
  'partner_title': {'uz': 'Hamkorlik', 'ru': 'Партнёрство'},
  'about_title': {'uz': 'Kompaniya haqida', 'ru': 'О компании'},
  'contacts_title': {'uz': 'Kontaktlar', 'ru': 'Контакты'},
  'rules_title': {'uz': 'Foydalanish qoidalari', 'ru': 'Правила пользования'},

  // Login
  'login_title': {'uz': 'Kirish', 'ru': 'Вход'},
  'login_btn': {'uz': 'Kirish', 'ru': 'Войти'},
  'enter_phone': {'uz': 'Telefon raqamingizni kiriting', 'ru': 'Введите ваш номер телефона'},
  'enter_sms': {'uz': 'SMS orqali kelgan kodni kiriting', 'ru': 'Введите код из SMS'},
  'change_phone': {'uz': 'Telefon raqamni o\'zgartirish', 'ru': 'Изменить номер телефона'},
  'accept_terms': {'uz': 'Ilovaga kirishdan avval foydalanish\nshartlari bilan tanishib chiqing', 'ru': 'Перед входом в приложение ознакомьтесь\nс условиями использования'},
  'loading': {'uz': 'Yuklanmoqda...', 'ru': 'Загрузка...'},
  'sms_code_placeholder': {'uz': 'SMS kod', 'ru': 'SMS-код'},
  'terms_title': {'uz': 'Foydalanish shartlari', 'ru': 'Условия использования'},
  'back_btn': {'uz': 'Orqaga', 'ru': 'Назад'},
  'enter_details_title': {'uz': 'Ma\'lumotlarni kiriting', 'ru': 'Введите данные'},
  'enter_address': {'uz': 'To\'liq yashash manzili', 'ru': 'Полный адрес проживания'},
  'enter_passport_details_title': {'uz': 'Pasport ma\'lumotlarini kiriting', 'ru': 'Введите паспортные данные'},
  'sending': {'uz': 'Yuborilmoqda...', 'ru': 'Отправка...'},
  'register_btn': {'uz': 'Ro\'yxatdan o\'tish', 'ru': 'Зарегистрироваться'},
  'guest_register_prompt': {'uz': 'Bu bo\'limdan foydalanish uchun ro\'yxatdan o\'tishingiz kerak', 'ru': 'Для использования этого раздела необходимо зарегистрироваться'},
  'login_btn_prompt': {'uz': 'Ro\'yxatdan o\'tish', 'ru': 'Регистрация / Вход'},

  // calculator helper
  'choose_image_error': {'uz': 'Tovar rasmini tanlang', 'ru': 'Выберите фото товара'},
  'calc_request_sent': {'uz': 'So\'rov yuborildi. Admin javob beradi.', 'ru': 'Запрос отправлен. Администратор ответит.'},
  'calc_description': {'uz': 'Tovar rasmi va o\'lchamlarini kiriting. Admin narxni hisoblab beradi.', 'ru': 'Введите фото и размеры товара. Администратор рассчитает стоимость.'},
  'choose_image': {'uz': 'Rasm tanlash', 'ru': 'Выбрать фото'},
  'image_chosen': {'uz': 'Rasm tanlandi', 'ru': 'Фото выбрано'},
  'weight_kg': {'uz': 'Og\'irlik (kg)', 'ru': 'Вес (кг)'},
  'length_cm': {'uz': 'Uzunlik (sm)', 'ru': 'Длина (см)'},
  'width_cm': {'uz': 'Kenglik (sm)', 'ru': 'Ширина (см)'},
  'height_cm': {'uz': 'Balandlik (sm)', 'ru': 'Высота (см)'},
  'comment_optional': {'uz': 'Izoh (ixtiyoriy)', 'ru': 'Комментарий (необязательно)'},

  // Cargo details & actions
  'cargo_photo': {'uz': 'Yuk rasmi', 'ru': 'Фото груза'},
  'all_track_codes': {'uz': 'Barcha trek raqamlar', 'ru': 'Все трек-коды'},
  'track_copied': {'uz': 'Trek raqam nusxalandi!', 'ru': 'Трек-код скопирован!'},
  'payment_already_made': {'uz': 'Bu buyurtma uchun to\'lov allaqachon amalga oshirilgan', 'ru': 'Оплата за этот заказ уже произведена'},
  'cash_payment': {'uz': 'Naqd to\'lov', 'ru': 'Наличный расчет'},
  'cash_payment_sub': {'uz': 'Yuk topshirish punktida naqd pul orqali to\'lash', 'ru': 'Оплата наличными в пункте выдачи'},
  'card_payment_sub': {'uz': 'Bank kartasi orqali to\'lab, chekni yuklash', 'ru': 'Оплата банковской картой и загрузка чека'},
  'order_id_not_found': {'uz': 'Buyurtma ID topilmadi', 'ru': 'ID заказа не найден'},
  'cash_method_selected': {'uz': 'Siz to\'lov turini naqd tanladingiz', 'ru': 'Вы выбрали оплату наличными'},
  'error_prefix': {'uz': 'Xatolik', 'ru': 'Ошибка'},
  'payment_method_change_confirm': {'uz': 'Avval {method} to\'lov usuli tanlandi. Siz to\'lov turini o\'zgartirmoqchimisiz?', 'ru': 'Ранее был выбран метод: {method}. Хотите изменить способ оплаты?'},
  'no_btn': {'uz': 'Yo\'q', 'ru': 'Нет'},
  'yes_btn': {'uz': 'Ha', 'ru': 'Да'},
  'order_details': {'uz': 'Buyurtma tafsilotlari', 'ru': 'Детали заказа'},
  'code_copied': {'uz': 'Kod nusxalandi!', 'ru': 'Код скопирован!'},
  'quantity_label': {'uz': 'Tovar soni', 'ru': 'Количество товара'},
  'scales': {'uz': 'Tarozi', 'ru': 'Весы'},
  'pay_now': {'uz': 'To\'lov qilish', 'ru': 'Оплатить'},
  'take_out': {'uz': 'Olib ketish', 'ru': 'Забрать'},
  'change_delivery': {'uz': "O'zgartirish", 'ru': 'Изменить'},
  'delivery_selected': {'uz': 'Tanlandi', 'ru': 'Выбрано'},
  'view_all': {'uz': 'Barchasini ko\'rish', 'ru': 'Посмотреть все'},
  'reys_label': {'uz': 'Reys', 'ru': 'Рейс'},
  'transport_type_label': {'uz': 'Transport turi', 'ru': 'Тип транспорта'},
  'date_label': {'uz': 'Sana', 'ru': 'Дата'},
  'payment_status_label': {'uz': 'To\'lov holati', 'ru': 'Статус оплаты'},
  'payment_method_label': {'uz': 'To\'lov usuli', 'ru': 'Способ оплаты'},
  'delivery_type_label': {'uz': 'Olib ketish turi', 'ru': 'Способ доставки'},
  'delivery_status_label': {'uz': 'Olib ketish holati', 'ru': 'Статус доставки'},
  'goods_description_label': {'uz': 'Tavsif (tovar)', 'ru': 'Описание (товар)'},
  'notes_label': {'uz': 'Izoh', 'ru': 'Примечание'},
  'choose_delivery_method': {'uz': 'Olib ketish usulini tanlang', 'ru': 'Выберите способ получения'},
  'office_delivery': {'uz': 'Ofisdan olib ketish', 'ru': 'Забрать из офиса'},
  'office_delivery_sub': {'uz': 'Beruniy 31 omboridan olib ketish', 'ru': 'Забрать со склада Беруни 31'},

  // Prices screen
  'avia_price': {'uz': 'Avia - narxi', 'ru': 'Авиа - стоимость'},
  'avto_price': {'uz': 'Avto - narxi', 'ru': 'Авто - стоимость'},
  'prices_disclaimer': {
    'uz': 'Narxlar admin panel orqali yangilanadi. Batafsil ma\'lumot uchun kontaktlar bo\'limiga murojaat qiling.',
    'ru': 'Цены обновляются через панель администратора. Для получения дополнительной информации обратитесь в раздел контактов.'
  },
  'main_phone': {'uz': 'Asosiy telefon', 'ru': 'Основной телефон'},

  // video tutorial
  'video_tutorial_short': {'uz': 'Video darslik', 'ru': 'Видеоурок'},
  'no_videos_found': {'uz': 'Hozircha videolar topilmadi', 'ru': 'Видео пока не найдены'},

  // general helpers
  'som': {'uz': 'so\'m', 'ru': 'сум'},
  'days': {'uz': 'kun', 'ru': 'дней'},
  'per_kg': {'uz': '1kg uchun', 'ru': 'за 1кг'},

  'pay_cash_verification': {'uz': 'Naqd to\'lov usuli tanlandi', 'ru': 'Выбран наличный расчет (проверка)'},
  'pay_card_verification': {'uz': 'Karta orqali to\'lov (tekshiruvda)', 'ru': 'Оплата картой (на проверке)'},
  'pay_verification': {'uz': 'Tekshiruvda', 'ru': 'На проверке'},
  'pay_cash_paid': {'uz': 'Naqd to\'lov qabul qilindi', 'ru': 'Наличный платеж принят'},
  'pay_card_paid': {'uz': 'Karta to\'lovi qabul qilindi', 'ru': 'Платеж по карте принят'},

  // Missing UI strings for full i18n
  'details_submitted': {'uz': 'Ma\'lumotlar yuborildi. Status: Kutilmoqda', 'ru': 'Данные отправлены. Статус: Ожидание'},
  'pickup_address': {'uz': 'Olib ketish manzili', 'ru': 'Адрес получения'},
  'weight_label': {'uz': 'Og\'irligi', 'ru': 'Вес'},
  'price_label': {'uz': 'Narxi', 'ru': 'Цена'},
  'kg_label': {'uz': 'Kg si', 'ru': 'Кг'},
  'pieces_unit': {'uz': 'dona', 'ru': 'шт.'},
  'office_delivery_selected': {'uz': 'Ofisdan olib ketish turi tanlandi', 'ru': 'Выбран самовывоз из офиса'},
  'close_btn': {'uz': 'Yopish', 'ru': 'Закрыть'},
  'choose_language': {'uz': 'Tilni tanlang', 'ru': 'Выберите язык'},
  'passport_front_side': {'uz': 'Old tomoni', 'ru': 'Лицевая сторона'},
  'passport_back_side': {'uz': 'Orqa tomoni', 'ru': 'Обратная сторона'},
  'passport_front_short': {'uz': 'Oldi', 'ru': 'Лицо'},
  'passport_back_short': {'uz': 'Orqa', 'ru': 'Оборот'},
  'add_new': {'uz': 'Yangi qo\'shish', 'ru': 'Добавить новый'},
  'retry': {'uz': 'Qayta urinish', 'ru': 'Повторить'},
  'error_occurred': {'uz': 'Xatolik yuz berdi', 'ru': 'Произошла ошибка'},
  'copied': {'uz': 'Nusxa olindi', 'ru': 'Скопировано'},
  'error_short': {'uz': 'Xato', 'ru': 'Ошибка'},
  'students_label': {'uz': 'O\'quvchilar', 'ru': 'Ученики'},
  'students_count_unit': {'uz': 'ta', 'ru': 'чел.'},
  'cargo_weight_label': {'uz': 'Yuk og\'irligi', 'ru': 'Вес груза'},
  'total_amount': {'uz': 'Jami summa', 'ru': 'Общая сумма'},
  'referral_subtitle': {'uz': 'Referral havolangiz orqali mijozlar qo\'shiladi', 'ru': 'Клиенты добавляются по вашей реферальной ссылке'},
  'bot_link': {'uz': 'Bot havolasi', 'ru': 'Ссылка на бота'},
  'bot_link_pending': {'uz': 'Bot havolasi tayyorlanmoqda', 'ru': 'Ссылка на бота готовится'},
  'bot_link_pending_sub': {'uz': 'Admin panelda Telegram bot username sozlang', 'ru': 'Укажите username Telegram-бота в панели администратора'},
  'activity_label': {'uz': 'Qaysi faoliyat yuritasiz?', 'ru': 'Чем вы занимаетесь?'},
  'students_count_q': {'uz': 'Nechta o\'quvchingiz bor?', 'ru': 'Сколько у вас учеников?'},
  'experience_q': {'uz': 'Nechi yillik tajriba?', 'ru': 'Сколько лет опыта?'},
  'dollar_rate': {'uz': 'Dollar kursi', 'ru': 'Курс доллара'},
  'calc_title_goods': {'uz': 'Kalkulyator (tovar)', 'ru': 'Калькулятор (товары)'},
  'card_load_error': {'uz': 'Karta ma\'lumotlarini yuklashda xatolik', 'ru': 'Ошибка загрузки данных карты'},
  'pnfl_label': {'uz': 'PNFL', 'ru': 'ПИНФЛ'},
  'unpaid': {'uz': 'To\'lanmagan', 'ru': 'Не оплачено'},
  'verification_cash': {'uz': 'Tekshiruvda (naqd)', 'ru': 'На проверке (наличные)'},
  'verification_card': {'uz': 'Tekshiruvda (karta)', 'ru': 'На проверке (карта)'},
  'flight_not_set': {'uz': 'Reys belgilanmagan', 'ru': 'Рейс не назначен'},
  'flight_prefix': {'uz': 'Reys', 'ru': 'Рейс'},
  'no_students_yet': {'uz': 'Hozircha o\'quvchilar yo\'q', 'ru': 'Пока нет учеников'},
  'no_data_yet': {'uz': 'Hozircha ma\'lumot topilmadi', 'ru': 'Данные пока не найдены'},
  'no_flights_yet': {'uz': 'Hozircha reyslar topilmadi', 'ru': 'Рейсы пока не найдены'},
  'added_students': {'uz': 'Qo\'shilgan o\'quvchilar', 'ru': 'Добавленные ученики'},
  'card_payment_title': {'uz': 'Karta orqali to\'lov', 'ru': 'Оплата картой'},
  'transfer_to_card': {'uz': 'Kartaga o\'tish uchun', 'ru': 'Для перевода на карту'},
  'upload_receipt_photo': {'uz': 'Chek rasmini yuklash', 'ru': 'Загрузить фото чека'},
  'rate_label': {'uz': 'Kurs', 'ru': 'Курс'},
  'post_send_title': {'uz': 'Pochta orqali yuborish', 'ru': 'Отправка почтой'},
  'select_post_service': {'uz': 'Pochta xizmatini tanlang:', 'ru': 'Выберите почтовую службу:'},
  'select_region_colon': {'uz': 'Viloyatni tanlang:', 'ru': 'Выберите область:'},
  'enter_district': {'uz': 'Tumanni kiriting:', 'ru': 'Введите район:'},
  'enter_address_colon': {'uz': 'Manzilni kiriting:', 'ru': 'Введите адрес:'},
  'enter_phone_colon': {'uz': 'Telefon raqamni kiriting:', 'ru': 'Введите номер телефона:'},
  'yandex_send_title': {'uz': 'Yandex orqali yetkazib berish', 'ru': 'Доставка через Yandex'},
  'enter_full_address': {'uz': 'To\'liq manzilni kiriting', 'ru': 'Введите полный адрес'},
  'guest_register_alt': {'uz': 'Bu bo\'limdan foydalanish uchun ro\'yxatdan o\'ting', 'ru': 'Для использования этого раздела зарегистрируйтесь'},
  'profile_not_loaded': {'uz': 'Profil ma\'lumotlari hozircha yuklanmadi. Backend yoqilgach pastga tortib yangilang.', 'ru': 'Данные профиля пока не загружены. Обновите страницу, потянув вниз, когда backend будет доступен.'},
  'uzpost_free': {'uz': 'UZPOST (bepul)', 'ru': 'UZPOST (бесплатно)'},
  'submit_application': {'uz': 'Ariza yuborish', 'ru': 'Отправить заявку'},
  'district_name_hint': {'uz': 'Tuman nomi', 'ru': 'Название района'},
  'enter_home_address': {'uz': 'Yashash manzilingizni kiriting:', 'ru': 'Введите адрес проживания:'},
  'street_hint': {'uz': 'Ko\'cha, uy, xonadon nomi', 'ru': 'Улица, дом, квартира'},
  'your_phone': {'uz': 'Telefon raqamingiz:', 'ru': 'Ваш номер телефона:'},
  'yandex_send_short': {'uz': 'Yandex orqali yuborish', 'ru': 'Отправка через Yandex'},
  'locate_on_map': {'uz': 'Joylashuvingizni xaritadan aniqlang', 'ru': 'Укажите местоположение на карте'},
  'map_drag_hint': {'uz': 'Xaritani barmoq bilan suring — pin markazda qoladi', 'ru': 'Перемещайте карту пальцем — метка остаётся в центре'},
  'geo_locating': {'uz': 'Joylashuvingiz olinmoqda...', 'ru': 'Определяем ваше местоположение...'},
  'geo_found': {'uz': 'Joylashuvingiz topildi — xaritani surib aniqlang', 'ru': 'Местоположение найдено — уточните на карте'},
  'geo_failed': {'uz': "Joylashuv olinmadi. Xaritani qo'lda suring.", 'ru': 'Не удалось получить геолокацию. Переместите карту вручную.'},
  'my_location': {'uz': 'Mening joylashuvim', 'ru': 'Моё местоположение'},
  'adjust_pin': {'uz': 'Pin joylashuvini to\'g\'rilash:', 'ru': 'Скорректируйте положение метки:'},
  'leave_application': {'uz': 'Ariza qoldirish', 'ru': 'Оставить заявку'},
  'profile_cache_shown': {'uz': 'Profil yangilanmadi, saqlangan ma\'lumot ko\'rsatilmoqda', 'ru': 'Профиль не обновлён, показаны сохранённые данные'},
  'profile_load_failed': {'uz': 'Profil yuklanmadi', 'ru': 'Не удалось загрузить профиль'},
  'jshshir_pnfl': {'uz': 'JSHSHIR (PNFL)', 'ru': 'ПИНФЛ'},
  'activity_prefix': {'uz': 'Faoliyat', 'ru': 'Деятельность'},
  'experience_prefix': {'uz': 'Tajriba', 'ru': 'Опыт'},
  'years_unit': {'uz': 'yil', 'ru': 'лет'},
  'accept_terms_required': {'uz': 'Foydalanish shartlarini tasdiqlang', 'ru': 'Подтвердите условия использования'},
  'confirm_btn': {'uz': 'Tasdiqlash', 'ru': 'Подтвердить'},
  'become_curator': {'uz': 'Kurator bo\'lish uchun anketa to\'ldiring', 'ru': 'Заполните анкету, чтобы стать партнёром'},
  'application_review_note': {'uz': 'Ma\'lumotlaringiz admin tomonidan ko\'rib chiqiladi.', 'ru': 'Ваши данные будут рассмотрены администратором.'},
  'warehouse_addresses_title': {'uz': 'Omborlar', 'ru': 'Склады'},
  'copy_tooltip': {'uz': 'Nusxalash', 'ru': 'Копировать'},
  'passport_series_format_error': {'uz': 'Pasport seriya formati xato (masalan, AA1234567)', 'ru': 'Неверный формат серии паспорта (например, AA1234567)'},
  'passport_photos_required': {'uz': 'Pasportning oldi va orqa tomoni rasmlarini yuklang', 'ru': 'Загрузите фото лицевой и оборотной стороны паспорта'},
  'warehouse_id_missing': {
    'uz': 'Shaxsiy ombor ID topilmadi. Profil tasdiqlangach qayta urinib ko\'ring.',
    'ru': 'Личный ID склада не найден. Повторите попытку после подтверждения профиля.',
  },


  'delivery_pending': {'uz': 'Kutilmoqda', 'ru': 'Ожидание'},
  'delivery_approved': {'uz': 'Tasdiqlangan', 'ru': 'Подтверждено'},

  'no_extra_passports': {'uz': 'Qo\'shimcha pasportlar qo\'shilmagan', 'ru': 'Дополнительные паспорта не добавлены'},

  'new_passport': {'uz': 'Yangi pasport', 'ru': 'Новый паспорт'},
  'passport_info': {'uz': 'Pasport ma\'lumotlari', 'ru': 'Паспортные данные'},
  'passport_update_subtitle': {'uz': 'Seriya, PNFL va telefon raqamni yangilang', 'ru': 'Обновите серию, ПИНФЛ и номер телефона'},
  'passport_series_label': {'uz': 'Pasport seriya', 'ru': 'Серия паспорта'},
  'pnfl_hint': {'uz': '14 xonali raqam', 'ru': '14-значный номер'},
  'phone_label': {'uz': 'Telefon raqam', 'ru': 'Номер телефона'},
  'saving': {'uz': 'Saqlanmoqda...', 'ru': 'Сохранение...'},
  'confirm_delete': {'uz': 'O\'chirishni tasdiqlang', 'ru': 'Подтвердите удаление'},
  'confirm_delete_passport': {'uz': 'Haqiqatan ham ushbu pasportni o\'chirmoqchisiz?', 'ru': 'Вы действительно хотите удалить этот паспорт?'},
  'passport_updated': {'uz': 'Pasport ma\'lumotlari yangilandi', 'ru': 'Паспортные данные обновлены'},
  'passport_deleted': {'uz': 'Pasport o\'chirildi', 'ru': 'Паспорт удалён'},
  'image_upload_error': {'uz': 'Rasm yuklashda xatolik', 'ru': 'Ошибка загрузки изображения'},
  'passport_added': {'uz': 'Yangi pasport muvaffaqiyatli qo\'shildi', 'ru': 'Новый паспорт успешно добавлен'},
  'extra_passport_subtitle': {'uz': 'Boshqa foydalanuvchi pasport ma\'lumotlarini kiritish', 'ru': 'Ввод паспортных данных другого пользователя'},
  'faq_warehouse_id': {'uz': 'Ombor ID qayerda?', 'ru': 'Где найти ID склада?'},
  'faq_orders_when': {'uz': 'Buyurtmalar qachon chiqadi?', 'ru': 'Когда появятся заказы?'},
  'faq_need_help': {'uz': 'Yordam kerak bo\'lsa?', 'ru': 'Нужна помощь?'},
  'faq_warehouse_id_body': {
    'uz': 'Asosiy sahifadagi Omborlar bo\'limida AVIA va AVTO ID ko\'rinadi.',
    'ru': 'AVIA и AVTO ID отображаются в разделе «Склады» на главной.',
  },
  'faq_orders_when_body': {
    'uz': 'Yuk topshirish punktiga kelganda yoki tizimga kiritilganda buyurtmalar bo\'limida ko\'rinadi.',
    'ru': 'Заказы появляются в разделе грузов, когда посылка прибыла в пункт выдачи или внесена в систему.',
  },
  'faq_need_help_body': {
    'uz': 'Kontaktlar yoki Yordam bo\'limi orqali kompaniya bilan bog\'laning.',
    'ru': 'Свяжитесь с компанией через «Контакты» или раздел «Помощь».',
  },
  'current_points': {'uz': 'Joriy ball', 'ru': 'Текущие баллы'},
  'zero_points': {'uz': 'U-0', 'ru': 'U-0'},
  'ball_status': {'uz': 'Status', 'ru': 'Статус'},
  'ball_next_level': {'uz': 'Keyingi darajagacha', 'ru': 'До следующего уровня'},
  'ball_max_level': {'uz': 'Eng yuqori daraja', 'ru': 'Максимальный уровень'},
  'ball_tier_bronze': {'uz': 'Bronza', 'ru': 'Бронза'},
  'ball_tier_silver': {'uz': 'Kumush', 'ru': 'Серебро'},
  'ball_tier_gold': {'uz': 'Oltin', 'ru': 'Золото'},
  'ball_tier_platinum': {'uz': 'Platinum', 'ru': 'Платина'},
  'ball_tier_vip': {'uz': 'VIP', 'ru': 'VIP'},
  'ball_tiers_list': {'uz': 'Barcha statuslar', 'ru': 'Все статусы'},
  'congrats_title': {'uz': 'Tabriklaymiz!', 'ru': 'Поздравляем!'},
  'congrats_balls': {'uz': 'Sizga {display} qo\'shildi', 'ru': 'Вам начислено {display}'},
  'congrats_sub': {
    'uz': 'Yukni olib ketganingiz va to\'lovingiz uchun ball qo\'shildi',
    'ru': 'Баллы начислены за оплату и получение груза',
  },
  'congrats_ok': {'uz': 'Ajoyib!', 'ru': 'Отлично!'},
  'application_sent': {'uz': 'Arizangiz yuborildi', 'ru': 'Ваша заявка отправлена'},
  'you_are_curator': {'uz': 'Siz kuratorsiz', 'ru': 'Вы партнёр'},
  'application_pending': {'uz': 'Ariza ko\'rib chiqilmoqda', 'ru': 'Заявка на рассмотрении'},
  'application_rejected': {'uz': 'Oldingi ariza rad etilgan', 'ru': 'Предыдущая заявка отклонена'},
  'resubmit': {'uz': 'Qayta yuborish', 'ru': 'Отправить повторно'},
  'schedule_title': {'uz': 'Reyslar taqvimi', 'ru': 'Расписание рейсов'},
  'please_upload_receipt': {'uz': 'Iltimos, chek rasmini yuklang', 'ru': 'Пожалуйста, загрузите фото чека'},
  'payment_receipt_sent': {'uz': 'To\'lov cheki yuborildi. Admin tasdiqlashini kuting.', 'ru': 'Чек об оплате отправлен. Дождитесь подтверждения администратора.'},
  'card_copied': {'uz': 'Karta raqami nusxalandi!', 'ru': 'Номер карты скопирован!'},
  'post_delivery_accepted': {'uz': 'Pochta orqali yetkazib berish arizasi qabul qilindi', 'ru': 'Заявка на доставку почтой принята'},
  'select_region': {'uz': 'Viloyatni tanlang', 'ru': 'Выберите область'},
  'yandex_delivery_accepted': {'uz': 'Yandex orqali yetkazib berish arizasi qabul qilindi', 'ru': 'Заявка на доставку через Yandex принята'},
  'students': {'uz': 'o\'quvchi', 'ru': 'учеников'},
  'card_payment': {'uz': 'Karta orqali', 'ru': 'Банковской картой'},
  'post_delivery': {'uz': 'Pochta orqali', 'ru': 'Почтой'},
  'post_delivery_sub': {'uz': 'Viloyatlar bo\'ylab yetkazib berish', 'ru': 'Доставка по областям'},
  'yandex_delivery': {'uz': 'Yandex orqali', 'ru': 'Через Yandex'},
  'yandex_delivery_sub': {'uz': 'Toshkent shahri ichida yetkazib berish', 'ru': 'Доставка по городу Ташкент'},
  'attention': {'uz': 'Diqqat', 'ru': 'Внимание'},
  'method_cash': {'uz': 'naqd', 'ru': 'наличные'},
  'method_card': {'uz': 'karta', 'ru': 'карта'},
  'method_selected': {'uz': 'tanlangan', 'ru': 'выбранный'},
  'all_track_codes_count': {'uz': 'Barcha trek raqamlar', 'ru': 'Все трек-коды'},
  'client_label': {'uz': 'Mijoz', 'ru': 'Клиент'},
  'profile_title': {'uz': 'Profil', 'ru': 'Профиль'},
  'cargo_nav': {'uz': 'Cargo', 'ru': 'Грузы'},
  'referral_link': {'uz': 'Referal havola', 'ru': 'Реферальная ссылка'},
  'upload_receipt': {'uz': 'Chek yuklash', 'ru': 'Загрузить чек'},
  'card_number': {'uz': 'Karta raqami', 'ru': 'Номер карты'},
  'delete_btn': {'uz': 'O\'chirish', 'ru': 'Удалить'},
  'cancel_btn': {'uz': 'Bekor qilish', 'ru': 'Отмена'},
  'edit_btn': {'uz': 'Tahrirlash', 'ru': 'Редактировать'},
  'no_notifications': {'uz': 'Bildirishnomalar yo\'q', 'ru': 'Нет уведомлений'},
  'notifications_hint': {
    'uz': 'Buyurtma holati o\'zgarganda bu yerda ko\'rinadi',
    'ru': 'Статус заказа изменится — уведомление появится здесь',
  },
  'mark_all_read': {'uz': 'O\'qildi', 'ru': 'Прочитано'},
  'just_now': {'uz': 'Hozirgina', 'ru': 'Только что'},
  'minutes_ago': {'uz': 'daqika oldin', 'ru': 'мин. назад'},
  'hours_ago': {'uz': 'soat oldin', 'ru': 'ч. назад'},
  'yesterday': {'uz': 'Kecha', 'ru': 'Вчера'},
  'days_ago': {'uz': 'kun oldin', 'ru': 'дн. назад'},
  'no_schedule': {'uz': 'Reyslar topilmadi', 'ru': 'Рейсы не найдены'},
  'default_pickup_address': {'uz': 'Beruniy ko\'chasi, 30', 'ru': 'ул. Беруни, 30'},
  'link_invalid': {'uz': 'Havola noto\'g\'ri', 'ru': 'Неверная ссылка'},
  'link_open_failed': {'uz': 'Havolani ochib bo\'lmadi', 'ru': 'Не удалось открыть ссылку'},
  'phone_not_found': {'uz': 'Telefon raqam topilmadi', 'ru': 'Номер телефона не найден'},
  'network_error': {'uz': 'Tarmoqda xatolik yuz berdi', 'ru': 'Произошла сетевая ошибка'},
  'pay_paid': {'uz': 'To\'langan', 'ru': 'Оплачено'},
};

class AppConfig {
  /// Production: https://utsgroup.uz
  /// Emulator: --dart-define=API_BASE_URL=http://10.0.2.2:8001
  static String get apiBaseUrl {
    const fromEnv = String.fromEnvironment('API_BASE_URL');
    if (fromEnv.isNotEmpty) return fromEnv;
    return 'https://utsgroup.uz';
  }

  static Uri uri(String path) {
    final base = apiBaseUrl.endsWith('/')
        ? apiBaseUrl.substring(0, apiBaseUrl.length - 1)
        : apiBaseUrl;
    final cleanPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$base$cleanPath');
  }

  static String resolveMediaUrl(String pathOrUrl) {
    final raw = pathOrUrl.trim();
    if (raw.isEmpty) return raw;
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    final base = apiBaseUrl.endsWith('/')
        ? apiBaseUrl.substring(0, apiBaseUrl.length - 1)
        : apiBaseUrl;
    return raw.startsWith('/') ? '$base$raw' : '$base/$raw';
  }
}

class ApiException implements Exception {
  ApiException(this.message, [this.statusCode]);

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ApiClient {
  static const _tokenKey = 'auth_token';

  String? _token;

  String? get token => _token;
  bool get isLoggedIn => _token != null && _token!.isNotEmpty;

  Future<void> restoreToken() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_tokenKey);
    _token = saved != null && saved.isNotEmpty ? saved : null;
  }

  Future<void> saveToken(String token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
  }

  Future<void> logout() async {
    _token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await clearCachedProfile();
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    bool auth = false,
  }) async {
    final response = await http.post(
      AppConfig.uri(path),
      headers: _headers(auth: auth),
      body: jsonEncode(body ?? {}),
    );
    return _decode(response);
  }

  Future<dynamic> patch(
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
  }) async {
    final response = await http.patch(
      AppConfig.uri(path),
      headers: _headers(auth: auth),
      body: jsonEncode(body ?? {}),
    );
    return _decode(response);
  }

  Future<dynamic> get(String path, {bool auth = true}) async {
    final response = await http.get(
      AppConfig.uri(path),
      headers: _headers(auth: auth),
    );
    return _decode(response);
  }
  Future<dynamic> delete(String path, {bool auth = true}) async {
    final response = await http.delete(
      AppConfig.uri(path),
      headers: _headers(auth: auth),
    );
    return _decode(response);
  }

  Future<Map<String, dynamic>> postMultipart(
    String path, {
    required Map<String, String> fields,
    Map<String, File> files = const {},
    bool auth = true,
  }) async {
    final request = http.MultipartRequest('POST', AppConfig.uri(path));
    request.headers.addAll(_headers(auth: auth)..remove('Content-Type'));
    request.fields.addAll(fields);
    for (final entry in files.entries) {
      request.files.add(
        await http.MultipartFile.fromPath(entry.key, entry.value.path),
      );
    }
    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);
    return _decode(response);
  }

  Future<Map<String, dynamic>> patchMultipart(
    String path, {
    required Map<String, String> fields,
    Map<String, File> files = const {},
    bool auth = true,
  }) async {
    final request = http.MultipartRequest('PATCH', AppConfig.uri(path));
    request.headers.addAll(_headers(auth: auth)..remove('Content-Type'));
    request.fields.addAll(fields);
    for (final entry in files.entries) {
      request.files.add(
        await http.MultipartFile.fromPath(entry.key, entry.value.path),
      );
    }
    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);
    return _asMap(_decode(response));
  }

  Map<String, String> _headers({required bool auth}) {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    if (auth && token != null) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  dynamic _decode(http.Response response) {
    dynamic data;
    try {
      data = response.body.isEmpty
          ? null
          : jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      data = response.body;
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return data ?? <String, dynamic>{};
    }

    var message = tr('network_error');
    if (data is Map<String, dynamic>) {
      message =
          data['message']?.toString() ??
          data['error']?.toString() ??
          data.values.map((value) => value.toString()).join('\n');
    } else if (data is String && data.trim().isNotEmpty) {
      message = data;
    }
    throw ApiException(message, response.statusCode);
  }
}

class UserProfile {
  UserProfile({
    required this.userId,
    required this.phone,
    required this.firstName,
    required this.lastName,
    required this.passportSeries,
    required this.pnfl,
    required this.birthDate,
    required this.address,
    required this.status,
    this.customerRole = 'oddiy',
    this.isCurator = false,
    this.referralLink = '',
    this.curatorStats,
    this.partnershipApplication,
    this.additionalPassportsCount = 0,
    this.ballBalance = 0,
    this.ballDisplay = 'U-0',
    this.pendingCelebration = false,
    this.celebrationDisplay = '',
    this.celebrationBalls = 0,
  });

  final String userId;
  final String phone;
  final String firstName;
  final String lastName;
  final String passportSeries;
  final String pnfl;
  final String birthDate;
  final String address;
  final String status;
  final String customerRole;
  final bool isCurator;
  final String referralLink;
  final Map<String, dynamic>? curatorStats;
  final Map<String, dynamic>? partnershipApplication;
  final int additionalPassportsCount;
  final int ballBalance;
  final String ballDisplay;
  final bool pendingCelebration;
  final String celebrationDisplay;
  final int celebrationBalls;

  String get fullName {
    final name = '$firstName $lastName'.trim();
    return name.isEmpty ? tr('client_label') : name;
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final celebration = json['celebration'] is Map
        ? Map<String, dynamic>.from(json['celebration'] as Map)
        : <String, dynamic>{};
    final balance = int.tryParse('${json['ball_balance'] ?? 0}') ?? 0;
    final display = _text(json['ball_display']);
    return UserProfile(
      userId: _text(json['user_id']),
      phone: _text(json['phone']),
      firstName: _text(json['first_name']),
      lastName: _text(json['last_name']),
      passportSeries: _text(
        json['passport_series'] ?? json['passport'] ?? json['passport_serial'],
      ),
      pnfl: _text(json['pnfl'] ?? json['pinfl'] ?? json['jshshir']),
      birthDate: _formatDateText(json['birth_date']),
      address: _text(json['address']),
      status: _text(json['status_display'] ?? json['status']),
      customerRole: _text(json['customer_role']) == '-'
          ? 'oddiy'
          : _text(json['customer_role']),
      isCurator:
          json['is_curator'] == true ||
          _text(json['customer_role']) == 'kurator',
      referralLink: _text(json['referral_link']) == '-'
          ? ''
          : _text(json['referral_link']),
      curatorStats: json['curator_stats'] is Map
          ? Map<String, dynamic>.from(json['curator_stats'] as Map)
          : null,
      partnershipApplication: json['application'] is Map
          ? Map<String, dynamic>.from(json['application'] as Map)
          : null,
      additionalPassportsCount: json['additional_passports_count'] as int? ?? 0,
      ballBalance: balance,
      ballDisplay: display == '-' ? 'U-$balance' : display,
      pendingCelebration: json['pending_celebration'] == true,
      celebrationDisplay: _text(celebration['display']) == '-'
          ? ''
          : _text(celebration['display']),
      celebrationBalls: int.tryParse('${celebration['balls'] ?? 0}') ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'phone': phone,
    'first_name': firstName,
    'last_name': lastName,
    'passport_series': passportSeries,
    'pnfl': pnfl,
    'birth_date': birthDate,
    'address': address,
    'status_display': status,
    'customer_role': customerRole,
    'is_curator': isCurator,
    'referral_link': referralLink,
    'curator_stats': curatorStats,
    'application': partnershipApplication,
    'additional_passports_count': additionalPassportsCount,
    'ball_balance': ballBalance,
    'ball_display': ballDisplay,
    'pending_celebration': pendingCelebration,
    if (celebrationDisplay.isNotEmpty)
      'celebration': {
        'balls': celebrationBalls,
        'display': celebrationDisplay,
      },
  };
}

const _profileCacheKey = 'cached_user_profile';

Future<UserProfile?> loadCachedProfile() async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString(_profileCacheKey);
  if (raw == null || raw.isEmpty) return null;
  try {
    return UserProfile.fromJson(
      Map<String, dynamic>.from(jsonDecode(raw) as Map),
    );
  } catch (_) {
    return null;
  }
}

Future<void> saveCachedProfile(Map<String, dynamic> data) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_profileCacheKey, jsonEncode(data));
}

Future<void> clearCachedProfile() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove(_profileCacheKey);
}

String _text(dynamic value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty || text == 'null' ? '-' : text;
}

String _formatDateText(dynamic value) {
  final raw = _text(value);
  if (raw == '-') return '-';
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  final day = parsed.day.toString().padLeft(2, '0');
  final month = parsed.month.toString().padLeft(2, '0');
  return '$day-$month-${parsed.year}';
}

String _uzbekPhoneDigits(String input) {
  var digits = input.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return '';
  if (digits.startsWith('998')) {
    digits = digits.substring(3);
  }
  if (digits.length > 9) {
    digits = digits.substring(0, 9);
  }
  return '998$digits';
}

String _formatUzbekPhoneLocal(String digits) {
  if (digits.isEmpty) return '';
  const groups = [2, 3, 2, 2];
  final parts = <String>[];
  var index = 0;
  for (final size in groups) {
    if (index >= digits.length) break;
    final end = index + size;
    parts.add(
      digits.substring(index, end > digits.length ? digits.length : end),
    );
    index += size;
  }
  return parts.join(' ');
}

String formatUzbekPhone(String input) {
  final digits = _uzbekPhoneDigits(input);
  if (digits.length <= 3) return UzbekPhoneInputFormatter.prefix.trimRight();
  final local = digits.substring(3);
  final localFormatted = _formatUzbekPhoneLocal(local);
  if (localFormatted.isEmpty) return UzbekPhoneInputFormatter.prefix;
  return '${UzbekPhoneInputFormatter.prefix}$localFormatted';
}

bool isCompleteUzbekPhone(String input) => _uzbekPhoneDigits(input).length == 12;

String normalizeUzbekPhoneForApi(String input) => _uzbekPhoneDigits(input);

class UzbekPhoneInputFormatter extends TextInputFormatter {
  static const prefix = '+998 ';

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.text.startsWith('+')) {
      final formatted = formatUzbekPhone(newValue.text);
      return TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }

    if (newValue.text.length < prefix.length) {
      return const TextEditingValue(
        text: prefix,
        selection: TextSelection.collapsed(offset: prefix.length),
      );
    }

    final localDigits = newValue.text
        .substring(prefix.length)
        .replaceAll(RegExp(r'[^0-9]'), '');
    final limited = localDigits.length > 9
        ? localDigits.substring(0, 9)
        : localDigits;
    final formatted = limited.isEmpty
        ? prefix
        : '$prefix${_formatUzbekPhoneLocal(limited)}';

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

String _absoluteMediaUrl(String? path) {
  final raw = path?.trim() ?? '';
  if (raw.isEmpty || raw == '-') return '';
  if (raw.startsWith('http')) return raw;
  final base = AppConfig.apiBaseUrl.endsWith('/')
      ? AppConfig.apiBaseUrl.substring(0, AppConfig.apiBaseUrl.length - 1)
      : AppConfig.apiBaseUrl;
  return '$base${raw.startsWith('/') ? raw : '/$raw'}';
}

String _apiDateFromDisplay(String value) {
  final raw = value.trim();
  final match = RegExp(r'^(\d{2})-(\d{2})-(\d{4})$').firstMatch(raw);
  if (match == null) return raw;
  return '${match.group(3)}-${match.group(2)}-${match.group(1)}';
}

String _profileStatusLabel(UserProfile? profile) {
  if (profile == null) return '';
  if (profile.isCurator) return tr('status_curator');
  final status = profile.status == '-'
      ? 'pending'
      : profile.status.toLowerCase();
  if (status.contains('approved') ||
      status.contains('tasdiq') ||
      status.contains('faol')) {
    return tr('status_active');
  }
  if (status.contains('rejected') || status.contains('rad')) {
    return tr('status_rejected');
  }
  return tr('status_pending');
}

bool _profileNeedsDetails(UserProfile profile) {
  return profile.firstName == '-' ||
      profile.lastName == '-' ||
      profile.passportSeries == '-' ||
      profile.pnfl == '-';
}

Future<Map<String, dynamic>?> _loadProfileMapWithFallback(ApiClient api) async {
  final cached = await loadCachedProfile();
  try {
    final data = await api.get('/api/auth/me/');
    final map = _asMap(data);
    await saveCachedProfile(map);
    return map;
  } catch (_) {
    return cached?.toJson();
  }
}

Future<void> openExternalUrl(String url) async {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) {
    throw ApiException(tr('link_invalid'));
  }
  if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
    throw ApiException(tr('link_open_failed'));
  }
}

Future<void> openPhone(String phone) async {
  final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
  if (digits.isEmpty) {
    throw ApiException(tr('phone_not_found'));
  }
  await openExternalUrl('tel:$digits');
}

Future<void> openMap(double lat, double lng, {String? label}) async {
  final query = label == null || label.isEmpty
      ? '$lat,$lng'
      : Uri.encodeComponent(label);
  await openExternalUrl(
    'https://www.google.com/maps/search/?api=1&query=$query',
  );
}

Map<String, dynamic> _asMap(dynamic data) {
  if (data is Map<String, dynamic>) return data;
  if (data is Map) return Map<String, dynamic>.from(data);
  return <String, dynamic>{};
}

Map<String, dynamic> _nestedMap(Map<String, dynamic> data, String key) {
  final value = data[key];
  return value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
}

class UtsApp extends StatefulWidget {
  const UtsApp({super.key});

  @override
  State<UtsApp> createState() => _UtsAppState();
}

class _UtsAppState extends State<UtsApp> {
  final ApiClient _api = ApiClient();
  var _ready = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await _api.restoreToken();
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('app_language') ?? 'uz';
    if (appLanguage.value != saved) {
      appLanguage.value = saved;
    }
    if (_api.isLoggedIn) {
      await _syncFcmTokenToServer(_api);
    }
    if (mounted) setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    // Native Android splash shows the logo once. Flutter must not show it again.
    if (!_ready) {
      return const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: Color(0xFF0A5C45),
          body: SizedBox.expand(),
        ),
      );
    }
    return MaterialApp(
      title: 'UTS Cargo',
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: media.textScaler.clamp(
              minScaleFactor: 1,
              maxScaleFactor: 1,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Poppins',
        colorScheme: ColorScheme.fromSeed(
          seedColor: _utsGreen,
          brightness: Brightness.light,
        ),
        textTheme: const TextTheme(
          bodyLarge: TextStyle(fontWeight: FontWeight.w400),
          bodyMedium: TextStyle(fontWeight: FontWeight.w400),
          bodySmall: TextStyle(fontWeight: FontWeight.w400),
          titleLarge: TextStyle(fontWeight: FontWeight.w600),
          titleMedium: TextStyle(fontWeight: FontWeight.w500),
          titleSmall: TextStyle(fontWeight: FontWeight.w500),
          labelLarge: TextStyle(fontWeight: FontWeight.w600),
          labelMedium: TextStyle(fontWeight: FontWeight.w500),
          labelSmall: TextStyle(fontWeight: FontWeight.w500),
        ),
        scaffoldBackgroundColor: _utsBackground,
        appBarTheme: const AppBarTheme(
          centerTitle: false,
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: _utsBackground,
          foregroundColor: _utsText,
          titleTextStyle: TextStyle(
            color: _utsText,
            fontSize: 28,
            height: 1.12,
            fontWeight: FontWeight.w600,
          ),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          shadowColor: _utsCardShadow,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: Color(0xFFE6ECE9)),
          ),
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 12),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: _utsGreen, width: 1.5),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: _utsGreen,
            minimumSize: const Size.fromHeight(58),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
            textStyle: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      home: ValueListenableBuilder<String>(
        valueListenable: appLanguage,
        builder: (context, lang, _) {
          return HomeShell(
            key: ValueKey('shell-$lang'),
            api: _api,
            onAuthChanged: () => setState(() {}),
          );
        },
      ),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.api, required this.onLoggedIn});

  final ApiClient api;
  final VoidCallback onLoggedIn;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _loginController = TextEditingController();
  final _codeController = TextEditingController();
  final _loginFocusNode = FocusNode();
  var _codeSent = false;
  var _acceptedTerms = false;
  var _loading = false;
  String? _message;

  bool get _canContinue =>
      isCompleteUzbekPhone(_loginController.text) &&
      _acceptedTerms &&
      !_loading;

  @override
  void initState() {
    super.initState();
    _loginFocusNode.addListener(_ensurePhonePrefix);
    _loginController.text = UzbekPhoneInputFormatter.prefix;
    _loginController.selection = TextSelection.collapsed(
      offset: UzbekPhoneInputFormatter.prefix.length,
    );
  }

  void _ensurePhonePrefix() {
    if (_loginFocusNode.hasFocus &&
        _loginController.text.length < UzbekPhoneInputFormatter.prefix.length) {
      _loginController.value = const TextEditingValue(
        text: UzbekPhoneInputFormatter.prefix,
        selection: TextSelection.collapsed(
          offset: UzbekPhoneInputFormatter.prefix.length,
        ),
      );
    }
  }

  @override
  void dispose() {
    _loginFocusNode.dispose();
    _loginController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _requestCode() async {
    if (!_acceptedTerms) {
      setState(() => _message = tr('accept_terms_required'));
      return;
    }
    await _run(() async {
      final login = normalizeUzbekPhoneForApi(_loginController.text);
      final response = await widget.api.post(
        '/api/auth/signin/',
        body: {'phone': login, 'login': login},
      );
      setState(() {
        _codeSent = true;
        final masked = response['masked_phone']?.toString();
        _message = masked == null
            ? response['message']?.toString()
            : '${response['message']} ($masked)';
      });
    });
  }

  Future<void> _verify() async {
    await _run(() async {
      final login = normalizeUzbekPhoneForApi(_loginController.text);
      await FcmService.instance.requestAndCacheToken();
      final fcm = await FcmService.instance.getToken() ?? '';
      final response = await widget.api.post(
        '/api/auth/verify/',
        body: {
          'phone': login,
          'login': login,
          'otp_code': _codeController.text.trim(),
          if (fcm.isNotEmpty) 'fcm_token': fcm,
        },
      );
      final token = response['token']?.toString();
      if (token == null || token.isEmpty) {
        throw ApiException('Token kelmadi');
      }
      await widget.api.saveToken(token);
      await _syncFcmTokenToServer(widget.api);
      widget.onLoggedIn();

      UserProfile? profile;
      try {
        final data = await widget.api.get('/api/auth/me/');
        final map = _asMap(data);
        await saveCachedProfile(map);
        profile = UserProfile.fromJson(map);
      } catch (_) {}

      if (!mounted) return;
      if (profile == null || _profileNeedsDetails(profile)) {
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => SignupDetailsScreen(
              api: widget.api,
              initialPhone: login,
              initialProfile: profile,
              onCompleted: widget.onLoggedIn,
            ),
          ),
        );
      } else {
        Navigator.of(context).pop();
      }
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _message = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _utsBackground,
      body: SafeArea(
        child: ScrollConfiguration(
          behavior: const _NoStretchScrollBehavior(),
          child: ListView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: const [
                  Text(
                    'O\'zbek',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
                  ),
                  SizedBox(width: 8),
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: _utsGreen,
                    child: Text(
                      'UZ',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              Text(
                _codeSent ? tr('confirm_btn') : tr('login_title'),
                style: const TextStyle(
                  color: _utsText,
                  fontSize: 28,
                  height: 1.05,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _codeSent
                    ? tr('enter_sms')
                    : tr('enter_phone'),
                style: const TextStyle(
                  color: _utsMuted,
                  fontSize: 19,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 26),
              _AuthTextField(
                controller: _loginController,
                focusNode: _loginFocusNode,
                hintText: '+998 94 000 00 00',
                keyboardType: TextInputType.phone,
                inputFormatters: [UzbekPhoneInputFormatter()],
                onChanged: (_) => setState(() {}),
              ),
              if (_codeSent) ...[
                const SizedBox(height: 14),
                _AuthTextField(
                  controller: _codeController,
                  hintText: tr('sms_code_placeholder'),
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                ),
                TextButton(
                  onPressed: _loading
                      ? null
                      : () => setState(() => _codeSent = false),
                  child: Text(tr('change_phone')),
                ),
              ],
              SizedBox(height: MediaQuery.of(context).size.height * 0.38),
              if (_message != null) ...[
                Text(
                  _message!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _utsGreen,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              FilledButton(
                onPressed: _codeSent
                    ? (_loading || _codeController.text.trim().isEmpty
                          ? null
                          : _verify)
                    : (_canContinue ? _requestCode : null),
                style: FilledButton.styleFrom(
                  disabledBackgroundColor: const Color(0xFFD9DADB),
                  disabledForegroundColor: Colors.white,
                ),
                child: Text(_loading ? tr('loading') : tr('login_btn')),
              ),
              const SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(
                    value: _acceptedTerms,
                    onChanged: _codeSent
                        ? null
                        : (value) =>
                              setState(() => _acceptedTerms = value ?? false),
                    side: const BorderSide(color: _utsMuted, width: 1.5),
                    activeColor: _utsGreen,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        tr('accept_terms'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: _utsMuted,
                          fontSize: 18,
                          height: 1.25,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              TextButton(
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const TermsScreen())),
                child: Text(
                  tr('terms_title'),
                  style: const TextStyle(
                    color: _utsGreen,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuthTextField extends StatelessWidget {
  const _AuthTextField({
    required this.controller,
    required this.hintText,
    required this.keyboardType,
    this.focusNode,
    this.inputFormatters,
    this.onChanged,
  });

  final TextEditingController controller;
  final String hintText;
  final TextInputType keyboardType;
  final FocusNode? focusNode;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w500),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: const TextStyle(
          color: Color(0xFF6F7774),
          fontWeight: FontWeight.w400,
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 22,
          vertical: 20,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _utsGreen, width: 1.6),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _utsGreen, width: 2),
        ),
      ),
    );
  }
}

class SignupDetailsScreen extends StatefulWidget {
  const SignupDetailsScreen({
    super.key,
    required this.api,
    required this.initialPhone,
    required this.onCompleted,
    this.initialProfile,
  });

  final ApiClient api;
  final String initialPhone;
  final UserProfile? initialProfile;
  final VoidCallback onCompleted;

  @override
  State<SignupDetailsScreen> createState() => _SignupDetailsScreenState();
}

class _SignupDetailsScreenState extends State<SignupDetailsScreen> {
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _address = TextEditingController();
  final _pnfl = TextEditingController();
  final _passport = TextEditingController();
  final _birthDate = TextEditingController();
  File? _front;
  File? _back;
  var _loading = false;
  String? _message;

  bool get _canSubmit =>
      _firstName.text.trim().isNotEmpty &&
      _lastName.text.trim().isNotEmpty &&
      _address.text.trim().isNotEmpty &&
      _pnfl.text.trim().length >= 14 &&
      _passport.text.trim().length >= 9 &&
      _birthDate.text.trim().isNotEmpty &&
      !_loading;

  @override
  void initState() {
    super.initState();
    for (final controller in [
      _firstName,
      _lastName,
      _address,
      _pnfl,
      _passport,
      _birthDate,
    ]) {
      controller.addListener(_refreshForm);
    }
    final profile = widget.initialProfile;
    if (profile != null) {
      if (profile.firstName != '-') _firstName.text = profile.firstName;
      if (profile.lastName != '-') _lastName.text = profile.lastName;
      if (profile.address != '-') _address.text = profile.address;
      if (profile.pnfl != '-') _pnfl.text = profile.pnfl;
      if (profile.passportSeries != '-') {
        _passport.text = profile.passportSeries;
      }
      if (profile.birthDate != '-') _birthDate.text = profile.birthDate;
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _firstName,
      _lastName,
      _address,
      _pnfl,
      _passport,
      _birthDate,
    ]) {
      controller.removeListener(_refreshForm);
    }
    _firstName.dispose();
    _lastName.dispose();
    _address.dispose();
    _pnfl.dispose();
    _passport.dispose();
    _birthDate.dispose();
    super.dispose();
  }

  void _refreshForm() {
    if (mounted) setState(() {});
  }

  Future<void> _pick(bool front) async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 82,
    );
    if (picked == null) return;
    setState(() {
      if (front) {
        _front = File(picked.path);
      } else {
        _back = File(picked.path);
      }
    });
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      final files = <String, File>{};
      if (_front != null) files['passport_front'] = _front!;
      if (_back != null) files['passport_back'] = _back!;
      final data = await widget.api.patchMultipart(
        '/api/auth/update/',
        fields: {
          'first_name': _firstName.text.trim(),
          'last_name': _lastName.text.trim(),
          'address': _address.text.trim(),
          'jshshir': _pnfl.text.trim(),
          'passport_series': _passport.text.trim().toUpperCase(),
          'birth_date': _apiDateFromDisplay(_birthDate.text),
          'phone': widget.initialPhone,
        },
        files: files,
      );
      await saveCachedProfile(data);
      widget.onCompleted();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('details_submitted')),
        ),
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _message = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _utsBackground,
      body: SafeArea(
        child: ScrollConfiguration(
          behavior: const _NoStretchScrollBehavior(),
          child: ListView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
            children: [
              Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      tr('back_btn'),
                      style: const TextStyle(
                        color: _utsGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      tr('enter_details_title'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 70),
                ],
              ),
              const SizedBox(height: 18),
              _RegisterInput(controller: _firstName, hint: tr('enter_first_name')),
              _RegisterInput(controller: _lastName, hint: tr('enter_last_name')),
              _RegisterInput(
                controller: _address,
                hint: tr('enter_address'),
              ),
              const SizedBox(height: 8),
              Text(
                tr('enter_passport_details_title'),
                style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 14),
              _RegisterInput(
                controller: _pnfl,
                hint: tr('enter_pnfl'),
                keyboardType: TextInputType.number,
              ),
              _RegisterInput(
                controller: _passport,
                hint: tr('enter_passport_series'),
                textCapitalization: TextCapitalization.characters,
              ),
              _RegisterInput(
                controller: _birthDate,
                hint: tr('enter_birthdate'),
                keyboardType: TextInputType.datetime,
                suffixIcon: const UtsIcon(
                  'calendar',
                  color: _utsGreen,
                  size: 24,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                tr('upload_passport_copy_title'),
                style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: _PassportUploadBox(
                      label: tr('passport_front_side'),
                      file: _front,
                      onTap: () => _pick(true),
                    ),
                  ),
                  const SizedBox(width: 22),
                  Expanded(
                    child: _PassportUploadBox(
                      label: tr('passport_back_side'),
                      file: _back,
                      onTap: () => _pick(false),
                    ),
                  ),
                ],
              ),
              if (_message != null) ...[
                const SizedBox(height: 14),
                Text(
                  _message!,
                  style: const TextStyle(
                    color: Color(0xFFB42318),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _canSubmit ? _submit : null,
                style: FilledButton.styleFrom(
                  disabledBackgroundColor: const Color(0xFFD9DADB),
                  disabledForegroundColor: Colors.white,
                ),
                child: Text(
                  _loading ? tr('sending') : tr('register_btn'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RegisterInput extends StatelessWidget {
  const _RegisterInput({
    required this.controller,
    required this.hint,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.suffixIcon,
  });

  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final Widget? suffixIcon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        textCapitalization: textCapitalization,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w500),
        decoration: InputDecoration(
          hintText: hint,
          suffixIcon: suffixIcon == null
              ? null
              : Padding(padding: const EdgeInsets.all(14), child: suffixIcon),
          hintStyle: const TextStyle(
            color: Color(0xFF69716E),
            fontWeight: FontWeight.w600,
          ),
          filled: true,
          fillColor: _utsBackground,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 22,
            vertical: 20,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFF9EA5A2), width: 1.5),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: _utsGreen, width: 1.8),
          ),
        ),
      ),
    );
  }
}

class _PassportUploadBox extends StatelessWidget {
  const _PassportUploadBox({
    required this.label,
    required this.file,
    required this.onTap,
  });

  final String label;
  final File? file;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 130,
        decoration: BoxDecoration(
          color: _utsBackground,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF9EA5A2), width: 1.5),
        ),
        alignment: Alignment.center,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            UtsIcon(
              file == null ? 'camera' : 'verified',
              color: file == null ? const Color(0xFF9EA5A2) : _utsGreen,
              size: 28,
            ),
            const SizedBox(height: 12),
            Text(
              file == null ? label : 'Yuklandi',
              style: TextStyle(
                color: file == null ? const Color(0xFF9EA5A2) : _utsGreen,
                fontSize: 17,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  static const _body =
      '''Ushbu shartlar "UTS" ilovasi va "MCHJ SADIKO EXPRESS" xizmatlaridan foydalanish tartibini belgilaydi. Ilovadan ro'yxatdan o'tish orqali siz ushbu shartlarga rozilik bildirasiz.

1. Ro'yxatdan o'tish va Identifikatsiya
Foydalanuvchi SMS-kod orqali tasdiqlangan telefon raqami yordamida ro'yxatdan o'tishi shart.
Xalqaro kurerlik xizmati talablariga muvofiq, foydalanuvchi o'zining haqiqiy ism-familiyasi va pasport ma'lumotlarini taqdim etishi shart.
Har bir foydalanuvchiga "UTS-100" formatidan boshlanuvchi shaxsiy ID biriktiriladi.

2. Yuk tashish qoidalari
Taqiqlangan buyumlar: Giyohvandlik vositalari, qurol-yarog', portlovchi va yonuvchan moddalar, suyuqliklar (ma'lum cheklovlar bilan), valyuta va qonun bilan taqiqlangan boshqa buyumlarni tashish qat'iyan man etiladi.
Mas'uliyat: Foydalanuvchi Xitoy internet-do'konlarida (Pinduoduo, Taobao va b.) ombor manzilini va o'z ID raqamini to'g'ri ko'rsatishga shaxsan javobgardir.

3. To'lovlar va Tariflar
Yuk tashish narxi yukning jismoniy og'irligi yoki hajmiy og'irligiga qarab joriy tariflar bo'yicha hisoblanadi. To'lovlar ilova ichidagi to'lov tizimlari orqali yoki yukni qabul qilish punktlarida amalga oshiriladi.

4. Yukni yetkazib berish va saqlash
Yukning holati (statusi) ilovada real vaqt rejimida yangilanib boradi. Omborga kelgan yuk uchun to'lov qilinganidan so'ng, foydalanuvchi yukni olib ketish usulini (o'zi olib ketish yoki kurer orqali) tanlashi mumkin.

© 2026 UTS | MCHJ SADIKO EXPRESS | Barcha huquqlar himoyalangan.''';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _utsBackground,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 64,
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const UtsIcon('close', color: _utsGreen, size: 28),
                  ),
                  Expanded(
                    child: Text(
                      tr('terms_title'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Container(
              color: _utsGreen,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              child: const Row(
                children: [
                  Expanded(child: _LanguagePill('O\'zbekcha')),
                  SizedBox(width: 12),
                  Expanded(child: _LanguagePill('Русский')),
                  SizedBox(width: 12),
                  Expanded(child: _LanguagePill('English')),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(0, 62, 0, 0),
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(34, 64, 34, 34),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(30),
                        topRight: Radius.circular(30),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('terms_title'),
                          style: const TextStyle(
                            color: _utsGreen,
                            fontSize: 35,
                            height: 1.08,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        SizedBox(height: 24),
                        Divider(color: _utsGreen, thickness: 3),
                        SizedBox(height: 36),
                        Text(
                          'Oxirgi yangilanish: 2026-yil 7-aprel',
                          style: TextStyle(
                            color: Color(0xFF535B58),
                            fontSize: 20,
                            fontStyle: FontStyle.italic,
                            height: 1.4,
                          ),
                        ),
                        SizedBox(height: 28),
                        Text(
                          _body,
                          textAlign: TextAlign.justify,
                          style: TextStyle(
                            color: Color(0xFF5B625F),
                            fontSize: 20,
                            height: 1.65,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LanguagePill extends StatelessWidget {
  const _LanguagePill(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

Future<void> showBallCelebrationDialog(BuildContext context, String display) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'ball-celebration',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 420),
    pageBuilder: (context, animation, secondaryAnimation) {
      return const SizedBox.shrink();
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
      );
      return FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.82, end: 1).animate(curved),
          child: Center(
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: MediaQuery.of(context).size.width * 0.86,
                padding: const EdgeInsets.fromLTRB(22, 28, 22, 22),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF0F172A), Color(0xFF14532D)],
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x66000000),
                      blurRadius: 28,
                      offset: Offset(0, 16),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.6, end: 1),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.elasticOut,
                      builder: (context, value, child) {
                        return Transform.scale(scale: value, child: child);
                      },
                      child: Container(
                        width: 78,
                        height: 78,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF22C55E).withValues(alpha: 0.18),
                          border: Border.all(color: const Color(0xFF86EFAC), width: 1.4),
                        ),
                        child: const Center(
                          child: UtsIcon('star', color: Color(0xFF86EFAC), size: 34),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      tr('congrats_title'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      tr('congrats_balls').replaceAll('{display}', display),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF86EFAC),
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      tr('congrats_sub'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 14.5,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF22C55E),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(
                          tr('congrats_ok'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.api, required this.onAuthChanged});

  final ApiClient api;
  final VoidCallback onAuthChanged;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  var _index = 0;
  var _dashboardRefresh = 0;
  Timer? _ballPollTimer;
  bool _celebrationShowing = false;
  bool _ballPollInFlight = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startBallPolling();
  }

  @override
  void dispose() {
    _ballPollTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() => _dashboardRefresh++);
      _checkBallCelebration(force: true);
      _startBallPolling();
    } else if (state == AppLifecycleState.paused) {
      _ballPollTimer?.cancel();
    }
  }

  void _startBallPolling() {
    _ballPollTimer?.cancel();
    if (!widget.api.isLoggedIn) return;
    _checkBallCelebration(force: true);
    _ballPollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _checkBallCelebration();
    });
  }

  Future<void> _checkBallCelebration({bool force = false}) async {
    if (!mounted || !widget.api.isLoggedIn) return;
    if (_celebrationShowing) return;
    if (_ballPollInFlight && !force) return;
    _ballPollInFlight = true;
    try {
      final data = await widget.api.get('/api/auth/balls/');
      final map = _asMap(data);
      final display = _text(map['ball_display']);
      if (display != '-' && display.isNotEmpty) {
        ballDisplayNotifier.value = display;
      }
      final pending = map['pending_celebration'] == true;
      final celebration = map['celebration'] is Map
          ? Map<String, dynamic>.from(map['celebration'] as Map)
          : <String, dynamic>{};
      final celebDisplay = _text(celebration['display']);
      if (pending && celebDisplay != '-' && celebDisplay.isNotEmpty) {
        await _showBallCelebrationLive(celebDisplay);
      }
    } catch (_) {
      // silent — polling
    } finally {
      _ballPollInFlight = false;
    }
  }

  Future<void> _showBallCelebrationLive(String display) async {
    if (!mounted || _celebrationShowing) return;
    _celebrationShowing = true;
    await showBallCelebrationDialog(context, display);
    try {
      final data = await widget.api.post(
        '/api/auth/balls/celebration-ack/',
        auth: true,
      );
      final map = _asMap(data);
      if (map.isNotEmpty) {
        await saveCachedProfile(map);
        final bal = _text(map['ball_display']);
        if (bal != '-') ballDisplayNotifier.value = bal;
        if (mounted) setState(() => _dashboardRefresh++);
      }
    } catch (_) {}
    if (mounted) {
      _celebrationShowing = false;
    }
  }

  Future<void> _openRegister() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LoginScreen(
          api: widget.api,
          onLoggedIn: () {
            widget.onAuthChanged();
            setState(() => _dashboardRefresh++);
            _startBallPolling();
          },
        ),
      ),
    );
    if (mounted) {
      setState(() => _dashboardRefresh++);
      _startBallPolling();
    }
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      DashboardScreen(
        key: ValueKey('dash-${widget.api.isLoggedIn}-$_dashboardRefresh'),
        api: widget.api,
        isLoggedIn: widget.api.isLoggedIn,
        onRegister: _openRegister,
        onGoToOrders: () {
          setState(() {
            _index = 1;
          });
        },
      ),
      widget.api.isLoggedIn
          ? CargoScreen(api: widget.api)
          : GuestRegisterPage(title: tr('cargo_nav'), onRegister: _openRegister),
      widget.api.isLoggedIn
          ? HelpScreen(api: widget.api)
          : GuestRegisterPage(title: tr('help_title'), onRegister: _openRegister),
      ProfileScreen(
        api: widget.api,
        onRegister: _openRegister,
        onLogout: () async {
          _ballPollTimer?.cancel();
          await widget.api.logout();
          ballDisplayNotifier.value = 'U-0';
          widget.onAuthChanged();
          setState(() {
            _index = 0;
            _dashboardRefresh++;
          });
        },
      ),
    ];
    return Scaffold(
      body: screens[_index],
      bottomNavigationBar: _UtsBottomNav(
        selectedIndex: _index,
        onSelected: (value) {
          setState(() {
            _index = value;
            if (value == 0) _dashboardRefresh++;
          });
          if (widget.api.isLoggedIn) {
            _checkBallCelebration(force: true);
          }
        },
      ),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.api,
    required this.isLoggedIn,
    required this.onRegister,
    this.onGoToOrders,
  });

  final ApiClient api;
  final bool isLoggedIn;
  final Future<void> Function() onRegister;
  final VoidCallback? onGoToOrders;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic>? _servicesInfo;
  UserProfile? _profile;
  List<dynamic>? _myCargos;
  int _unreadNotifications = 0;

  @override
  void initState() {
    super.initState();
    _loadServicesInfo();
    _loadProfile();
    _loadMyCargos();
    _loadUnreadNotifications();
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isLoggedIn != widget.isLoggedIn) {
      _loadProfile();
      _loadServicesInfo();
      _loadMyCargos();
      _loadUnreadNotifications();
    }
  }

  Future<void> _loadMyCargos() async {
    if (!widget.isLoggedIn) {
      if (mounted) setState(() => _myCargos = null);
      return;
    }
    try {
      final data = await widget.api.get('/api/cargo/my-cargos/');
      final items = _extractList(data);
      if (mounted) setState(() => _myCargos = items);
    } catch (_) {}
  }

  Future<void> _loadProfile() async {
    if (!widget.isLoggedIn) {
      if (mounted) setState(() => _profile = null);
      return;
    }
    final cached = await loadCachedProfile();
    if (cached != null && mounted && _profile == null) {
      setState(() => _profile = cached);
      if (cached.ballDisplay.isNotEmpty) {
        ballDisplayNotifier.value = cached.ballDisplay;
      }
    }
    try {
      final data = await widget.api.get('/api/auth/me/');
      final map = _asMap(data);
      await saveCachedProfile(map);
      if (mounted) {
        final profile = UserProfile.fromJson(map);
        setState(() => _profile = profile);
        if (profile.ballDisplay.isNotEmpty) {
          ballDisplayNotifier.value = profile.ballDisplay;
        }
      }
    } catch (error) {
      final fallback = cached ?? await loadCachedProfile();
      if (mounted) {
        setState(() => _profile = fallback);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              fallback != null
                  ? tr('profile_cache_shown')
                  : '${tr('profile_load_failed')}: $error',
            ),
          ),
        );
      }
      if (kDebugMode) {
        debugPrint('Profil yuklanmadi: $error');
      }
    }
  }

  Future<void> _loadServicesInfo() async {
    try {
      final data = await widget.api.get(
        '/api/services/services-info/',
        auth: widget.isLoggedIn,
      );
      if (mounted) setState(() => _servicesInfo = _asMap(data));
    } catch (_) {}
  }

  Future<void> _loadUnreadNotifications() async {
    if (!widget.isLoggedIn) {
      if (mounted) setState(() => _unreadNotifications = 0);
      return;
    }
    try {
      final data = await widget.api.get('/api/notifications/unread-count/');
      final map = _asMap(data);
      final count = int.tryParse('${map['unread_count'] ?? 0}') ?? 0;
      if (mounted) setState(() => _unreadNotifications = count < 0 ? 0 : count);
    } catch (_) {}
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      _loadServicesInfo(),
      _loadProfile(),
      _loadMyCargos(),
      _loadUnreadNotifications(),
    ]);
  }

  void _requireAuth(VoidCallback action) {
    if (!widget.isLoggedIn) {
      widget.onRegister();
      return;
    }
    action();
  }

  Future<void> _open(Widget screen) {
    return Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => screen));
  }

  Future<void> _showDashboardSheet({
    required String title,
    Future<dynamic> Function()? future,
    required List<Widget> Function(BuildContext, dynamic) builder,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (_) =>
          DashboardBottomSheet(title: title, future: future, builder: builder),
    );
  }

  void _openContactsSheet() {
    _showDashboardSheet(
      title: tr('contacts'),
      future: () => Future.value(_servicesInfo ?? widget.api.get('/api/services/services-info/', auth: false)),
      builder: _buildContactsContent,
    );
  }

  void _openPricesSheet() {
    _showDashboardSheet(
      title: tr('prices'),
      future: () => Future.value(_servicesInfo ?? widget.api.get('/api/services/services-info/', auth: false)),
      builder: _buildPricesContent,
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openPartnership() async {
    if (!widget.isLoggedIn) {
      await widget.onRegister();
      if (!widget.isLoggedIn) return;
    }
    await Future.wait([_loadProfile(), _loadServicesInfo()]);
    if (!mounted) return;
    await _open(PartnershipScreen(api: widget.api, onChanged: () async {
      await Future.wait([_loadProfile(), _loadServicesInfo()]);
    }));
    if (!mounted) return;
    await Future.wait([_loadProfile(), _loadServicesInfo()]);
  }

  void _openPoints() {
    // Kurator: avval U-ball (APK/Mini bir xil), keyin kurator statistikasi
    final display = ballDisplayNotifier.value.isNotEmpty
        ? ballDisplayNotifier.value
        : (_profile?.ballDisplay ?? 'U-0');
    if (_profile?.isCurator == true) {
      _showDashboardSheet(
        title: tr('points'),
        future: () => widget.api.get('/api/auth/curator-stats/'),
        builder: (context, data) => [
          ..._buildPointsInfoContent(display),
          const SizedBox(height: 16),
          ..._buildCuratorPointsContent(context, data),
        ],
      );
      return;
    }
    _showDashboardSheet(
      title: tr('points'),
      builder: (context, data) => _buildPointsInfoContent(display),
    );
  }

  Future<void> _openPickup() async {
    final pickup = _nestedMap(_servicesInfo ?? {}, 'pickup');
    final name = _text(pickup['name']);
    final mapName = _text(pickup['map_name'] ?? pickup['name']);
    final lat = double.tryParse('${pickup['lat']}');
    final lng = double.tryParse('${pickup['lng']}');
    if (lat != null && lng != null) {
      try {
        await openMap(
          lat,
          lng,
          label: mapName == '-' ? (name == '-' ? null : name) : mapName,
        );
      } catch (error) {
        _showMessage(error.toString());
      }
      return;
    }
    await _open(
      SimpleInfoScreen(
        title: tr('pickup_address'),
        body: name == '-' ? tr('default_pickup_address') : name,
      ),
    );
  }

  void _openWarehouseSheet() {
    _requireAuth(() {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black54,
        builder: (_) => WarehouseBottomSheet(api: widget.api, initialData: _servicesInfo),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final clientId = _profile?.userId.isNotEmpty == true
        ? _profile!.userId
        : 'UT-2076';

    return Scaffold(
      body: SafeArea(
        top: false,
        child: ScrollConfiguration(
          behavior: const _NoStretchScrollBehavior(),
          child: RefreshIndicator(
            color: _utsGreen,
            onRefresh: _refreshAll,
            child: ListView(
              padding: EdgeInsets.zero,
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
              children: [
                _HomeHeader(
                  clientId: clientId,
                  onPickupTap: _openPickup,
                  statusLabel: widget.isLoggedIn
                      ? _profileStatusLabel(_profile)
                      : '',
                  unreadNotifications: _unreadNotifications,
                  onNotificationsTap: () => _requireAuth(() async {
                    await _open(NotificationsScreen(api: widget.api));
                    await _loadUnreadNotifications();
                  }),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _FeatureCard(
                              iconName: 'ban',
                              title: tr('feat_prohibited'),
                              outlined: true,
                              onTap: () => _open(
                                ProhibitedItemsScreen(api: widget.api),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _FeatureCard(
                              iconName: 'calc',
                              title: tr('feat_calc'),
                              outlined: true,
                              onTap: () => _requireAuth(
                                () => _open(CalculatorScreen(api: widget.api)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _FeatureCard(
                              iconName: 'flight',
                              title: tr('feat_schedule'),
                              outlined: true,
                              onTap: () =>
                                  _open(FlightsScreen(api: widget.api)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      GestureDetector(
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => MyOrdersScreen(api: widget.api),
                            ),
                          );
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              tr('my_orders'),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: _utsText,
                              ),
                            ),
                            const Icon(
                              Icons.arrow_forward_ios,
                              size: 16,
                              color: _utsGreen,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      ..._buildHomeOrdersList(),
                      const SizedBox(height: 24),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                ValueListenableBuilder<String>(
                                  valueListenable: ballDisplayNotifier,
                                  builder: (context, ballDisplay, _) {
                                    return _ScoreCard(
                                      onTap: _openPoints,
                                      subtitle: ballDisplay.isNotEmpty
                                          ? ballDisplay
                                          : (_profile?.ballDisplay ?? 'U-0'),
                                    );
                                  },
                                ),
                                const SizedBox(height: 12),
                                _WarehouseCard(onTap: _openWarehouseSheet),
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _VideoLessonsCard(
                              onTap: () =>
                                  _open(VideoTutorialsScreen(api: widget.api)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _NarxlarHamkorlikRow(
                        servicesInfo: _servicesInfo,
                        onNarxlar: _openPricesSheet,
                        onHamkorlik: _openPartnership,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _SmallActionCard(
                              iconName: 'company',
                              title: tr('about_company'),
                              onTap: () =>
                                  _open(AboutCompanyScreen(api: widget.api)),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _SmallActionCard(
                              iconName: 'contacts',
                              title: tr('contacts'),
                              onTap: _openContactsSheet,
                            ),
                          ),
                        ],
                      ),
                      if (!widget.isLoggedIn) ...[
                        const SizedBox(height: 20),
                        RegisterPrompt(onRegister: widget.onRegister),
                      ],
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildHomeOrdersList() {
    if (!widget.isLoggedIn) {
      return [
        Center(
          child: Text(
            tr('login_to_view_orders'),
            style: const TextStyle(color: _utsMuted, fontSize: 16),
          ),
        ),
      ];
    }
    if (_myCargos == null) {
      return const [
        Center(child: CircularProgressIndicator()),
      ];
    }
    final list = _myCargos!;
    final arrived = list.where((item) {
      final map = Map<String, dynamic>.from(item as Map);
      final status = _text(map['status']).toLowerCase();
      return status == 'punktda' || status == 'arrived' || status.contains('punkt') || status.contains('keldi') || status.contains('arriv');
    }).toList();

    if (arrived.isEmpty) {
      return [
        Center(
          child: Text(
            tr('no_packages_at_pickup'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _utsMuted,
              fontSize: 16,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
      ];
    }

    return arrived.map((item) {
      final map = Map<String, dynamic>.from(item as Map);
      return _CargoOrderCard(
        item: map,
        api: widget.api,
        onPaymentChanged: _loadMyCargos,
      );
    }).toList();
  }
}

class _NoStretchScrollBehavior extends ScrollBehavior {
  const _NoStretchScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const ClampingScrollPhysics();
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.clientId,
    required this.onPickupTap,
    required this.onNotificationsTap,
    this.statusLabel = '',
    this.unreadNotifications = 0,
  });

  final String clientId;
  final VoidCallback onPickupTap;
  final VoidCallback onNotificationsTap;
  final String statusLabel;
  final int unreadNotifications;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 54, 16, 22),
      decoration: const BoxDecoration(
        color: _utsGreen,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 10,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: const UtsIcon('passport', color: _utsGreen, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('id_number'),
                      style: TextStyle(
                        color: Color(0xBFFFFFFF),
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      clientId,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (statusLabel.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFD54A),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            statusLabel,
                            style: const TextStyle(
                              color: Colors.black,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              InkWell(
                onTap: onNotificationsTap,
                borderRadius: BorderRadius.circular(35),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x22000000),
                            blurRadius: 10,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: const UtsIcon('bell', color: _utsGreen, size: 22),
                    ),
                    if (unreadNotifications > 0)
                      Positioned(
                        right: -2,
                        top: -2,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE11D48),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            unreadNotifications > 99 ? '99+' : '$unreadNotifications',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TapSurface extends StatelessWidget {
  const _TapSurface({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: child,
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.iconName,
    required this.title,
    required this.onTap,
    this.outlined = false,
  });

  final String iconName;
  final String title;
  final VoidCallback onTap;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    return _TapSurface(
      onTap: onTap,
      child: Container(
        height: 110,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: outlined ? Border.all(color: _utsGreen, width: 1.5) : null,
          boxShadow: const [
            BoxShadow(
              color: _utsCardShadow,
              blurRadius: 14,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UtsIconBadge(
              name: iconName,
              size: 34,
              iconSize: 18,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_utsGreenSoft, _utsGreen],
              ),
            ),
            const Spacer(),
            _ResponsiveText(
              text: title,
              maxLines: 2,
              style: const TextStyle(
                color: _utsText,
                fontSize: 13.5,
                height: 1.25,
                fontWeight: FontWeight.w500,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.onTap, this.subtitle = '0'});

  final VoidCallback onTap;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return _TapSurface(
      onTap: onTap,
      child: Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: _homeCardDecoration(),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    tr('points'),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      height: 1,
                    ),
                  ),
                ],
              ),
            ),
            const UtsIconBadge(
              name: 'star',
              size: 40,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_utsGreenSoft, _utsGreen],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VideoLessonsCard extends StatelessWidget {
  const _VideoLessonsCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _TapSurface(
      onTap: onTap,
      child: Container(
        height: 148,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF00664F), Color(0xFF009A70)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: const UtsIcon('video', color: _utsGreen, size: 24),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ResponsiveText(
                    text: tr('video_tutorials'),
                    maxLines: 2,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Row(
              children: [
                _MarketBadge(assetPath: 'assets/marketplaces/pinduoduo.png'),
                SizedBox(width: 10),
                _MarketBadge(assetPath: 'assets/marketplaces/taobao.png'),
                SizedBox(width: 10),
                _MarketBadge(assetPath: 'assets/marketplaces/alibaba.png'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MarketBadge extends StatelessWidget {
  const _MarketBadge({required this.assetPath});

  final String assetPath;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: Image.asset(
        assetPath,
        width: 38,
        height: 38,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return Container(
            width: 38,
            height: 38,
            color: const Color(0xFFFF7A00),
            alignment: Alignment.center,
            child: const UtsIcon('store', color: Colors.white, size: 20),
          );
        },
      ),
    );
  }
}

class _ResponsiveText extends StatelessWidget {
  const _ResponsiveText({
    required this.text,
    required this.style,
    this.maxLines,
  });

  final String text;
  final TextStyle style;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final baseSize = style.fontSize ?? 14;
        final scale = constraints.maxWidth < 120
            ? constraints.maxWidth / 120
            : 1;
        return Text(
          text,
          maxLines: maxLines,
          overflow: maxLines == null
              ? TextOverflow.clip
              : TextOverflow.ellipsis,
          style: style.copyWith(
            fontSize: baseSize * scale.clamp(0.82, 1.0),
            height: style.height,
          ),
        );
      },
    );
  }
}

class _WarehouseCard extends StatelessWidget {
  const _WarehouseCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _TapSurface(
      onTap: onTap,
      child: Container(
        height: 68,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF00664F), Color(0xFF08A871)],
          ),
          borderRadius: BorderRadius.circular(17),
        ),
        child: Row(
          children: [
            const UtsIcon('warehouse', color: Colors.white, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: _ResponsiveText(
                text: tr('warehouse_addresses'),
                maxLines: 1,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NarxlarHamkorlikRow extends StatelessWidget {
  const _NarxlarHamkorlikRow({
    required this.servicesInfo,
    required this.onNarxlar,
    required this.onHamkorlik,
  });

  final Map<String, dynamic>? servicesInfo;
  final VoidCallback onNarxlar;
  final VoidCallback onHamkorlik;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: _TapSurface(
            onTap: onNarxlar,
            child: Container(
              height: 68,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: _homeCardDecoration(),
              child: Row(
                children: [
                  const UtsIconBadge(
                    name: 'price',
                    size: 38,
                    iconSize: 22,
                    radius: 14,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          tr('prices'),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const UtsIcon('chevron', color: _utsMuted, size: 18),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(flex: 2, child: _HamkorlikButton(onTap: onHamkorlik)),
      ],
    );
  }
}

class _HamkorlikButton extends StatelessWidget {
  const _HamkorlikButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _TapSurface(
      onTap: onTap,
      child: Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF00664F), Color(0xFF08A871)],
          ),
          borderRadius: BorderRadius.circular(17),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const UtsIcon('learning', color: Colors.white, size: 22),
            const SizedBox(width: 6),
            Text(
              tr('partnership'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w500,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SmallActionCard extends StatelessWidget {
  const _SmallActionCard({
    required this.iconName,
    required this.title,
    required this.onTap,
  });

  final String iconName;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _TapSurface(
      onTap: onTap,
      child: Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: _homeCardDecoration(),
        child: Row(
          children: [
            UtsIconBadge(
              name: iconName,
              size: 40,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_utsGreenSoft, _utsGreen],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ResponsiveText(
                text: title,
                maxLines: 2,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.2,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RegisterPrompt extends StatelessWidget {
  const RegisterPrompt({super.key, required this.onRegister});

  final Future<void> Function() onRegister;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onRegister,
      style: FilledButton.styleFrom(
        backgroundColor: _utsGreen,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(72),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(fontSize: 21, fontWeight: FontWeight.w600),
        elevation: 8,
        shadowColor: const Color(0x3300664F),
      ),
      child: Text(tr('register_btn')),
    );
  }
}

BoxDecoration _homeCardDecoration() {
  return BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: const Color(0xFFE6ECE9)),
    boxShadow: const [
      BoxShadow(color: _utsCardShadow, blurRadius: 20, offset: Offset(0, 8)),
      BoxShadow(color: Color(0x0800664F), blurRadius: 4, offset: Offset(0, 1)),
    ],
  );
}

class GuestRegisterPage extends StatelessWidget {
  const GuestRegisterPage({
    super.key,
    required this.title,
    required this.onRegister,
  });

  final String title;
  final Future<void> Function() onRegister;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _utsBackground,
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
        children: [
          const SizedBox(height: 80),
          const Center(
            child: UtsIconBadge(name: 'profile', size: 74, iconSize: 38),
          ),
          const SizedBox(height: 18),
          Text(
            tr('guest_register_alt'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _utsMuted,
              fontSize: 18,
              height: 1.35,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 26),
          RegisterPrompt(onRegister: onRegister),
        ],
      ),
    );
  }
}

class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  String _filter = 'all';
  int _refreshKey = 0;

  Widget _buildFilterChip(String label, String value) {
    final active = _filter == value;
    return GestureDetector(
      onTap: () => setState(() => _filter = value),
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? _utsGreen : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active ? _utsGreen : const Color(0xFFE6ECE9),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : _utsText,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshablePage(
      key: ValueKey(_refreshKey),
      title: tr('my_orders'),
      future: () => widget.api.get('/api/cargo/my-cargos/'),
      builder: (context, data) {
        final items = _extractList(data);
        if (items.isEmpty) {
          return [EmptyState(text: tr('no_cargos_found'))];
        }

        final filtered = items.where((item) {
          final map = Map<String, dynamic>.from(item as Map);
          final status = _text(map['status']).toLowerCase();
          
          if (_filter == 'transit') {
            return status == 'in_transit' || status.contains('yo') || status.contains('trans');
          }
          if (_filter == 'punktda') {
            return status == 'punktda' || status == 'arrived' || status.contains('punkt') || status.contains('keldi') || status.contains('arriv');
          }
          if (_filter == 'delivered') {
            return status == 'delivered' || status == 'olib_ketilgan' || status.contains('topshir') || status.contains('olib') || status.contains('deliv');
          }
          return true;
        }).toList();

        return [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              children: [
                _buildFilterChip(tr('filter_all'), 'all'),
                _buildFilterChip(tr('filter_transit'), 'transit'),
                _buildFilterChip(tr('filter_at_point'), 'punktda'),
                _buildFilterChip(tr('filter_delivered'), 'delivered'),
              ],
            ),
          ),
          if (filtered.isEmpty)
            EmptyState(text: tr('no_matching_cargos'))
          else
            ...filtered.map((item) {
              final map = Map<String, dynamic>.from(item as Map);
              return _CargoOrderCard(
                item: map,
                api: widget.api,
                showTrackCodeAsTitle: false,
                onPaymentChanged: () {
                  setState(() {
                    _refreshKey++;
                  });
                },
              );
            }),
        ];
      },
    );
  }
}

class CargoScreen extends StatefulWidget {
  const CargoScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<CargoScreen> createState() => _CargoScreenState();
}

class _CargoScreenState extends State<CargoScreen> {
  String _filter = 'all'; // 'all', 'transit', 'punktda', 'delivered'
  String _searchQuery = '';
  int _refreshKey = 0;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Widget _buildFilterChip(String label, String value) {
    final active = _filter == value;
    return GestureDetector(
      onTap: () => setState(() => _filter = value),
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? _utsGreen : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active ? _utsGreen : const Color(0xFFE6ECE9),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : _utsText,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshablePage(
      key: ValueKey(_refreshKey),
      title: tr('cargo_nav'),
      future: () => widget.api.get('/api/cargo/my-cargos/'),
      builder: (context, data) {
        final items = _extractList(data);
        if (items.isEmpty) {
          return [
            _buildCargoSearchField(),
            const SizedBox(height: 12),
            EmptyState(text: tr('no_cargos_found')),
          ];
        }

        final List<Map<String, dynamic>> trackItems = [];
        for (final item in items) {
          final map = Map<String, dynamic>.from(item as Map);
          final rawCodes = map['track_code'] ?? map['track_codes'] ?? map['code'] ?? map['receipt_code'] ?? '';
          final List<String> codes = rawCodes.toString().split(RegExp(r'[\s,\n\r]+')).where((s) => s.trim().isNotEmpty).toList();
          if (codes.isEmpty) {
            trackItems.add({
              'track': map['code'] ?? '—',
              'order': map,
            });
          } else {
            for (final c in codes) {
              trackItems.add({
                'track': c,
                'order': map,
              });
            }
          }
        }

        final q = _searchQuery.trim().toLowerCase();
        final filtered = trackItems.where((tItem) {
          final map = tItem['order'] as Map<String, dynamic>;
          final track = (tItem['track'] as String).toLowerCase();
          final flight = _text(map['flight_name']).toLowerCase();
          final status = _text(map['status']).toLowerCase();

          if (q.isNotEmpty && !track.contains(q) && !flight.contains(q)) {
            return false;
          }

          if (_filter == 'transit') {
            return status == 'in_transit' || status.contains('yo') || status.contains('trans');
          }
          if (_filter == 'punktda') {
            return status == 'punktda' || status == 'arrived' || status.contains('punkt') || status.contains('keldi') || status.contains('arriv');
          }
          if (_filter == 'delivered') {
            return status == 'delivered' || status == 'olib_ketilgan' || status.contains('topshir') || status.contains('olib') || status.contains('deliv');
          }
          return true; // 'all'
        }).toList();

        return [
          _buildCargoSearchField(),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              children: [
                _buildFilterChip(tr('filter_all'), 'all'),
                _buildFilterChip(tr('filter_transit'), 'transit'),
                _buildFilterChip(tr('filter_at_point'), 'punktda'),
                _buildFilterChip(tr('filter_delivered'), 'delivered'),
              ],
            ),
          ),
          if (filtered.isEmpty)
            EmptyState(text: tr('no_matching_cargos'))
          else
            ...filtered.map((tItem) {
              final map = tItem['order'] as Map<String, dynamic>;
              final track = tItem['track'] as String;
              return _CargoOrderCard(
                item: map,
                api: widget.api,
                showTrackCodeAsTitle: true,
                specificTrackCode: track,
                onPaymentChanged: () {
                  setState(() {
                    _refreshKey++;
                  });
                },
              );
            }),
        ];
      },
    );
  }

  Widget _buildCargoSearchField() {
    return TextField(
      controller: _searchController,
      onChanged: (value) => setState(() => _searchQuery = value),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: tr('cargo_search_hint'),
        hintStyle: const TextStyle(
          color: _utsMuted,
          fontWeight: FontWeight.w500,
          fontSize: 14,
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        prefixIcon: const Icon(Icons.search, color: _utsMuted, size: 22),
        suffixIcon: _searchQuery.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close, size: 18, color: _utsMuted),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
              ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE6ECE9)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _utsGreen, width: 1.4),
        ),
      ),
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: _utsText,
      ),
    );
  }
}
class _CargoOrderCard extends StatelessWidget {
  const _CargoOrderCard({
    required this.item,
    required this.api,
    this.onPaymentChanged,
    this.showTrackCodeAsTitle = false,
    this.specificTrackCode,
  });

  final Map<String, dynamic> item;
  final ApiClient api;
  final VoidCallback? onPaymentChanged;
  final bool showTrackCodeAsTitle;
  final String? specificTrackCode;

  Color get _statusColor {
    final status = _text(item['status'] ?? item['status_display']).toLowerCase();
    if (status.contains('topshir') || status.contains('delivered')) return const Color(0xFF16A34A);
    if (status.contains('yo') || status.contains('transit')) return const Color(0xFF2563EB);
    if (status.contains('punkt') || status.contains('ombor') || status.contains('keldi')) return const Color(0xFF0F766E);
    return const Color(0xFFD97706);
  }

  @override
  Widget build(BuildContext context) {
    final status = _text(item['status_display'] ?? item['status_label'] ?? item['status']);
    final flight = _text(item['flight_name']);
    final weight = item['weight'] ?? 0.0;
    final price = item['price_usd'] ?? 0.0;
    final paymentStatus = _text(item['payment_status']).toLowerCase();
    final paymentMethod = _text(item['payment_method']).toLowerCase();

    String? paymentLabel;
    Color? paymentColor;
    if (paymentStatus == 'verification') {
      paymentColor = const Color(0xFFD97706);
      if (paymentMethod == 'cash') {
        paymentLabel = tr('pay_cash_verification');
      } else if (paymentMethod == 'card') {
        paymentLabel = tr('pay_card_verification');
      } else {
        paymentLabel = tr('pay_verification');
      }
    } else if (paymentStatus == 'paid') {
      paymentColor = const Color(0xFF16A34A);
      paymentLabel = paymentMethod == 'cash' ? tr('pay_cash_paid') : (paymentMethod == 'card' ? tr('pay_card_paid') : tr('pay_paid'));
    }

    final cardContent = Padding(
      padding: EdgeInsets.all(showTrackCodeAsTitle ? 12 : 16),
      child: Row(
        children: [
          UtsIconBadge(
            name: 'flight',
            size: showTrackCodeAsTitle ? 34 : 46,
            iconSize: showTrackCodeAsTitle ? 18 : null,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_utsGreenSoft, _utsGreen],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  showTrackCodeAsTitle
                      ? (specificTrackCode ?? _text(item['track_code'] ?? item['code']))
                      : (flight == '—' || flight.isEmpty ? tr('flight_not_set') : '${tr('flight_prefix')}: $flight'),
                  maxLines: showTrackCodeAsTitle ? null : 1,
                  overflow: showTrackCodeAsTitle ? null : TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: showTrackCodeAsTitle ? 15 : 17,
                    fontWeight: FontWeight.w700,
                    color: _utsText,
                  ),
                ),
                if (!showTrackCodeAsTitle) ...[
                  const SizedBox(height: 4),
                  Text(
                    '$weight kg   •   \$$price',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: _utsMuted,
                    ),
                  ),
                  if (paymentLabel != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      paymentLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: paymentColor,
                      ),
                    ),
                  ],
                ] else ...[
                  const SizedBox(height: 4),
                  Text(
                    flight == '—' || flight.isEmpty ? tr('flight_not_set') : '${tr('flight_prefix')}: $flight',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: _utsMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: _statusColor.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: _statusColor.withValues(alpha: .22)),
            ),
            child: Text(
              status,
              style: TextStyle(
                color: _statusColor,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (!showTrackCodeAsTitle) ...[
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, color: _utsMuted, size: 22),
          ],
        ],
      ),
    );

    Future<void> onTapAction() async {
      final result = await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CargoOrderDetailScreen(
            item: item,
            api: api,
          ),
        ),
      );
      if (result == true) onPaymentChanged?.call();
    }

    if (showTrackCodeAsTitle) {
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE6ECE9)),
        ),
        child: cardContent,
      );
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTapAction,
        child: cardContent,
      ),
    );
  }
}

class CargoOrderDetailScreen extends StatefulWidget {
  const CargoOrderDetailScreen({super.key, required this.item, required this.api});

  final Map<String, dynamic> item;
  final ApiClient api;

  @override
  State<CargoOrderDetailScreen> createState() => _CargoOrderDetailScreenState();
}

class _CargoOrderDetailScreenState extends State<CargoOrderDetailScreen> {
  late Map<String, dynamic> _item;
  bool _submittingDelivery = false;

  @override
  void initState() {
    super.initState();
    _item = Map<String, dynamic>.from(widget.item);
  }

  Color get _statusColor {
    final status = _text(_item['status'] ?? _item['status_display']).toLowerCase();
    if (status.contains('topshir') || status.contains('delivered')) return const Color(0xFF16A34A);
    if (status.contains('yo') || status.contains('transit')) return const Color(0xFF2563EB);
    if (status.contains('punkt') || status.contains('ombor') || status.contains('keldi')) return const Color(0xFF0F766E);
    return const Color(0xFFD97706);
  }

  List<String> get _trackCodes {
    final raw = _text(_item['track_code'] ?? _item['code'] ?? _item['receipt_code']);
    if (raw.isEmpty || raw == '—' || raw == '-') return const [];
    return raw
        .split(RegExp(r'[,\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  void _showWeightInfo(BuildContext context) {
    final weight = _item['weight'] ?? 0.0;
    final price = _item['price_usd'] ?? 0.0;
    final hasPhoto = _text(_item['photo_url']).startsWith('http') || _item['photo_available'] == true;
    final photoUrl = _text(_item['photo_url']);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 48,
                    height: 5,
                    margin: const EdgeInsets.only(bottom: 18),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD1D5DB),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                const Text(
                  'Yuk rasmi',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _utsText),
                ),
                const SizedBox(height: 14),
                if (hasPhoto && photoUrl.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.network(
                      photoUrl.startsWith('http')
                          ? photoUrl
                          : AppConfig.resolveMediaUrl(photoUrl),
                      width: double.infinity,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) => Container(
                        height: 180,
                        color: const Color(0xFFF3F7F6),
                        alignment: Alignment.center,
                        child: const Icon(Icons.broken_image, color: Colors.grey, size: 40),
                      ),
                    ),
                  )
                else
                  Container(
                    height: 160,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F7F6),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(Icons.image_not_supported_outlined, color: _utsMuted, size: 40),
                  ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F7F6),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Expanded(child: _CargoDetailTile(label: tr('weight_label'), value: '$weight kg')),
                      const SizedBox(width: 10),
                      Expanded(child: _CargoDetailTile(label: tr('price_label'), value: '\$$price')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showAllTrackCodes(BuildContext context, List<String> codes) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(
                width: 48,
                height: 5,
                decoration: BoxDecoration(
                  color: const Color(0xFFD1D5DB),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(
                  children: [
                    Text(
                      "${tr('all_track_codes_count')} (${codes.length})",
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: _utsText),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  itemCount: codes.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final c = codes[index];
                    return GestureDetector(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: c));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(tr('track_copied'))),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F7F6),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.qr_code_2, size: 17, color: _utsGreen),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                c,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: _utsText,
                                ),
                              ),
                            ),
                            const Icon(Icons.copy, size: 16, color: _utsMuted),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _handlePayment(BuildContext context) {
    final paymentStatus = _text(_item['payment_status']).toLowerCase();
    final paymentMethod = _text(_item['payment_method']).toLowerCase();
    if (paymentStatus == 'paid') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('payment_already_made')),
          backgroundColor: const Color(0xFF16A34A),
        ),
      );
      return;
    }
    if (paymentStatus == 'verification') {
      if (paymentMethod == 'card') {
        return;
      }
      _showChangeMethodDialog(context, paymentMethod);
      return;
    }
    _showPaymentMethodSelector(context);
  }

  Future<void> _showPaymentMethodSelector(BuildContext context) async {
    final method = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 48,
                  height: 5,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D5DB),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              Text(
                tr('payment_method_label'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _utsText),
              ),
              const SizedBox(height: 18),
              _PaymentMethodTile(
                icon: Icons.money,
                title: tr('cash_payment'),
                subtitle: tr('cash_payment_sub'),
                onTap: () => Navigator.of(context).pop('cash'),
              ),
              const SizedBox(height: 12),
              _PaymentMethodTile(
                icon: Icons.credit_card,
                title: tr('card_payment'),
                subtitle: tr('card_payment_sub'),
                onTap: () => Navigator.of(context).pop('card'),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
    if (method == null || !context.mounted) return;

    if (method == 'cash') {
      await _submitPayment(context, 'cash', null);
    } else if (method == 'card') {
      final result = await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CardPaymentScreen(item: _item, api: widget.api),
        ),
      );
      if (result == true && context.mounted) {
        setState(() {
          _item['payment_status'] = 'verification';
          _item['payment_method'] = 'card';
        });
      }
    }
  }

  Future<void> _submitPayment(BuildContext context, String method, File? receipt) async {
    final orderId = _item['id']?.toString() ?? '';
    if (orderId.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('order_id_not_found'))),
        );
      }
      return;
    }
    try {
      final files = receipt == null ? <String, File>{} : <String, File>{'receipt': receipt};
      await widget.api.postMultipart(
        '/api/cargo/payment/',
        fields: {'order_id': orderId, 'payment_method': method},
        files: files,
      );
      setState(() {
        _item['payment_status'] = 'verification';
        _item['payment_method'] = method;
      });
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('cash_method_selected')),
            backgroundColor: const Color(0xFF16A34A),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${tr('error_prefix')}: $error'), backgroundColor: const Color(0xFFE11D48)),
        );
      }
    }
  }

  void _showChangeMethodDialog(BuildContext context, String currentMethod) {
    final methodName = currentMethod == 'cash' ? tr('method_cash') : (currentMethod == 'card' ? tr('method_card') : tr('method_selected'));
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          tr('attention'),
          style: const TextStyle(color: _utsText, fontWeight: FontWeight.bold, fontSize: 18),
        ),
        content: Text(
          tr('payment_method_change_confirm').replaceAll('{method}', methodName),
          style: const TextStyle(color: _utsText, fontSize: 14.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('no_btn'), style: const TextStyle(color: _utsMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _utsGreen,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              Navigator.of(context).pop();
              _showPaymentMethodSelector(context);
            },
            child: Text(tr('yes_btn'), style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showDeliveryOptions(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 48,
                  height: 5,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D5DB),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              Text(
                tr('choose_delivery_method'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _utsText),
              ),
              const SizedBox(height: 18),
              _DeliveryOptionTile(
                icon: Icons.store,
                title: tr('office_delivery'),
                subtitle: tr('office_delivery_sub'),
                onTap: () {
                  Navigator.of(context).pop();
                  _submitOfficeDelivery();
                },
              ),
              const SizedBox(height: 12),
              _DeliveryOptionTile(
                icon: Icons.local_shipping,
                title: tr('post_delivery'),
                subtitle: tr('post_delivery_sub'),
                onTap: () async {
                  Navigator.of(context).pop();
                  final result = await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PostDeliveryScreen(item: _item, api: widget.api),
                    ),
                  );
                  if (result == true && mounted) {
                    setState(() {
                      _item['delivery_type'] = 'post';
                      _item['delivery_status'] = 'pending';
                    });
                  }
                },
              ),
              const SizedBox(height: 12),
              _DeliveryOptionTile(
                icon: Icons.delivery_dining,
                title: tr('yandex_delivery'),
                subtitle: tr('yandex_delivery_sub'),
                onTap: () async {
                  Navigator.of(context).pop();
                  final result = await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => YandexDeliveryScreen(item: _item, api: widget.api),
                    ),
                  );
                  if (result == true && mounted) {
                    setState(() {
                      _item['delivery_type'] = 'yandex';
                      _item['delivery_status'] = 'pending';
                    });
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }





  Future<void> _submitOfficeDelivery() async {
    setState(() => _submittingDelivery = true);
    final orderId = _item['id']?.toString() ?? '';
    try {
      await widget.api.postMultipart(
        '/api/cargo/delivery/',
        fields: {
          'order_id': orderId,
          'delivery_type': 'office',
        },
      );
      setState(() {
        _item['delivery_type'] = 'office';
        _item['delivery_status'] = 'pending';
        final st = _text(_item['status']).toLowerCase();
        if (st == 'olib_ketilgan' || st == 'delivered') {
          _item['status'] = 'punktda';
          _item['status_display'] = tr('status_at_point');
        }
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('office_delivery_selected')),
            backgroundColor: const Color(0xFF16A34A),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${tr('error_prefix')}: $e'),
            backgroundColor: const Color(0xFFE11D48),
          ),
        );
      }
    } finally {
      setState(() => _submittingDelivery = false);
    }
  }





  Widget _buildDetailRow(String label, String value, {bool? isPaid, Color? valueColor}) {
    if (value.isEmpty || value == '-') value = '—';
    Color finalColor = valueColor ?? _utsText;
    if (isPaid != null) {
      finalColor = isPaid ? const Color(0xFF16A34A) : const Color(0xFFE11D48);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Text(label, style: const TextStyle(color: _utsMuted, fontSize: 14, fontWeight: FontWeight.w500)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(color: finalColor, fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = _text(_item['status_display'] ?? _item['status_label'] ?? _item['status']);
    final flight = _text(_item['flight_name']);
    final clientId = _text(_item['client_id'] ?? _item['user_id']);
    final created = _text(_item['created_at']);
    final weight = _item['weight'] ?? 0.0;
    final price = _item['price_usd'] ?? 0.0;
    final transportType = _text(_item['transport_type']).toUpperCase();
    final paymentStatus = _text(_item['payment_status']).toLowerCase();
    final paymentMethod = _text(_item['payment_method']).toLowerCase();
    final description = _text(_item['description']);
    final notes = _text(_item['notes']);
    final quantity = _item['quantity'] ?? 1;
    final isPaid = paymentStatus == 'paid';
    final isVerification = paymentStatus == 'verification';
    final trackCodes = _trackCodes;

    final deliveryType = _text(_item['delivery_type']);
    final deliveryStatus = _text(_item['delivery_status']);
    final deliveryLocked = (deliveryType == 'yandex' || deliveryType == 'post') &&
        (deliveryStatus == 'approved' || deliveryStatus == 'sent');

    String paymentStatusLabel;
    Color paymentStatusColor;
    if (isPaid) {
      paymentStatusLabel = paymentMethod == 'cash' ? tr('pay_cash_paid') : (paymentMethod == 'card' ? tr('pay_card_paid') : tr('pay_paid'));
      paymentStatusColor = const Color(0xFF16A34A);
    } else if (isVerification) {
      paymentStatusLabel = paymentMethod == 'cash' ? tr('verification_cash') : (paymentMethod == 'card' ? tr('verification_card') : tr('pay_verification'));
      paymentStatusColor = const Color(0xFFD97706);
    } else {
      paymentStatusLabel = tr('unpaid');
      paymentStatusColor = const Color(0xFFE11D48);
    }

    String deliveryTypeDisplay = '—';
    if (deliveryType == 'office') {
      deliveryTypeDisplay = tr('office_delivery');
    } else if (deliveryType == 'post') {
      deliveryTypeDisplay = tr('post_delivery');
    } else if (deliveryType == 'yandex') {
      deliveryTypeDisplay = tr('yandex_delivery');
    }

    String deliveryStatusDisplay = '—';
    if (deliveryStatus == 'pending') {
      deliveryStatusDisplay = deliveryType == 'office'
          ? tr('delivery_selected')
          : tr('application_pending');
    } else if (deliveryStatus == 'approved' || deliveryStatus == 'sent') {
      deliveryStatusDisplay = tr('delivery_approved');
    }

    final statusRaw = _text(_item['status']).toLowerCase();
    final isActuallyDelivered = statusRaw == 'olib_ketilgan' ||
        statusRaw == 'delivered' ||
        statusRaw.contains('topshir');
    final hasDeliveryType = deliveryType.isNotEmpty && deliveryType != '-';
    final canChooseDelivery = isPaid && !isActuallyDelivered && !deliveryLocked;

    return Scaffold(
      backgroundColor: _utsBackground,
      appBar: AppBar(
        backgroundColor: _utsBackground,
        elevation: 0,
        foregroundColor: _utsText,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(true),
        ),
        title: Text(
          tr('order_details'),
          style: const TextStyle(color: _utsText, fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  UtsIconBadge(
                    name: 'flight',
                    size: 52,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [_utsGreenSoft, _utsGreen],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          flight != '-' && flight.isNotEmpty
                              ? flight
                              : tr('flight_not_set'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                            color: _utsText,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: _statusColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: _statusColor.withValues(alpha: 0.2)),
                          ),
                          child: Text(
                            status,
                            style: TextStyle(
                              color: _statusColor,
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE3ECEA)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: _CargoDetailTile(label: tr('id_number'), value: clientId)),
                        const SizedBox(width: 10),
                        Expanded(child: _CargoDetailTile(label: tr('quantity_label'), value: '$quantity ${tr('pieces_unit')}')),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(child: _CargoDetailTile(label: tr('price_label'), value: '\$$price')),
                        const SizedBox(width: 10),
                        Expanded(child: _CargoDetailTile(label: tr('kg_label'), value: '$weight kg')),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _CargoActionButton(
                      icon: 'scale',
                      label: tr('scales'),
                      onTap: () => _showWeightInfo(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _CargoActionButton(
                      icon: 'money',
                      label: isPaid
                          ? tr('pay_paid')
                          : (isVerification ? tr('pay_verification') : tr('pay_now')),
                      filled: true,
                      color: isPaid
                          ? const Color(0xFF16A34A)
                          : (isVerification ? const Color(0xFFD97706) : _utsGreen),
                      onTap: () => _handlePayment(context),
                    ),
                  ),
                ],
              ),
              if (canChooseDelivery) ...[
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _utsGreen,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: Icon(hasDeliveryType ? Icons.edit_outlined : Icons.outbox, size: 20),
                    label: Text(
                      hasDeliveryType ? tr('change_delivery') : tr('take_out'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    onPressed: _submittingDelivery ? null : () => _showDeliveryOptions(context),
                  ),
                ),
              ],
              if (trackCodes.isNotEmpty) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ...trackCodes.take(6).map((c) => GestureDetector(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: c));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(tr('track_copied'))),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFFE3ECEA)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.qr_code_2, size: 15, color: _utsGreen),
                                const SizedBox(width: 6),
                                Text(
                                  c,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: _utsText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )),
                    if (trackCodes.length > 6)
                      GestureDetector(
                        onTap: () => _showAllTrackCodes(context, trackCodes),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: _utsGreen.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _utsGreen.withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${tr('view_all')} (${trackCodes.length})',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: _utsGreen,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.chevron_right, size: 15, color: _utsGreen),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE3ECEA)),
                ),
                child: Column(
                  children: [
                    _buildDetailRow(tr('reys_label'), flight),
                    _buildDetailRow(tr('transport_type_label'), transportType),
                    _buildDetailRow(tr('date_label'), created.length > 10 ? created.substring(0, 10) : created),
                    _buildDetailRow(
                      tr('payment_status_label'),
                      paymentStatusLabel,
                      valueColor: paymentStatusColor,
                    ),
                    _buildDetailRow(
                      tr('payment_method_label'),
                      paymentMethod == 'cash'
                          ? tr('method_cash')
                          : (paymentMethod == 'card' ? tr('method_card') : "—"),
                    ),
                    if (deliveryType.isNotEmpty && deliveryType != '-') ...[
                      _buildDetailRow(tr('delivery_type_label'), deliveryTypeDisplay),
                      _buildDetailRow(tr('delivery_status_label'), deliveryStatusDisplay, valueColor: deliveryStatus == 'approved' ? const Color(0xFF16A34A) : const Color(0xFFD97706)),
                    ],
                    _buildDetailRow(tr('goods_description_label'), description),
                    _buildDetailRow(tr('notes_label'), notes),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeliveryOptionTile extends StatelessWidget {
  const _DeliveryOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF3F7F6),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE3ECEA)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: _utsGreen,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: _utsText,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: _utsMuted,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: _utsMuted, size: 20),
          ],
        ),
      ),
    );
  }
}

class _PaymentMethodTile extends StatelessWidget {
  const _PaymentMethodTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF3F7F6),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE3ECEA)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: _utsGreen,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _utsText,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: _utsMuted,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: _utsMuted, size: 20),
          ],
        ),
      ),
    );
  }
}

class _CargoDetailTile extends StatelessWidget {
  const _CargoDetailTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: _utsMuted, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14.5, color: _utsText, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _CargoActionButton extends StatelessWidget {
  const _CargoActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
    this.color,
  });

  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? _utsGreen;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: filled ? c : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: filled ? c : const Color(0xFFDDE6E3)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            UtsIcon(icon, size: 17, color: filled ? Colors.white : c),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: filled ? Colors.white : c,
              ),
            ),
          ],
        ),
      ),
    );
  }
}


class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final List<Map<String, dynamic>> _messages = [];
  Timer? _poller;
  String? _error;
  var _loading = true;
  var _loadingMessages = false;
  var _sending = false;

  @override
  void initState() {
    super.initState();
    _reloadMessages(showLoading: true, scrollToEnd: true);
    _poller = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) _reloadMessages();
    });
  }

  @override
  void dispose() {
    _poller?.cancel();
    _scrollController.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadMessages() async {
    final data = await widget.api.get('/api/services/chat/');
    return _extractList(
      data,
    ).whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<void> _reloadMessages({
    bool showLoading = false,
    bool scrollToEnd = false,
  }) async {
    if (_loadingMessages) return;
    _loadingMessages = true;
    if (showLoading && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final messages = await _loadMessages();
      if (!mounted) return;
      final shouldScroll =
          scrollToEnd ||
          messages.length > _messages.length ||
          (_scrollController.hasClients &&
              _scrollController.position.pixels >=
                  _scrollController.position.maxScrollExtent - 80);
      setState(() {
        _messages
          ..clear()
          ..addAll(messages);
        _loading = false;
        _error = null;
      });
      if (shouldScroll) _scrollToEnd();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    } finally {
      _loadingMessages = false;
    }
  }

  Future<void> _refresh() async {
    await _reloadMessages(showLoading: _messages.isEmpty, scrollToEnd: true);
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _sendMessage() async {
    final message = _controller.text.trim();
    if (message.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.api.post(
        '/api/services/chat/',
        auth: true,
        body: {'message': message},
      );
      _controller.clear();
      await _reloadMessages(scrollToEnd: true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 56,
        titleSpacing: 16,
        title: Text(tr('help_title')),
      ),
      body: Column(
        children: [
          Expanded(
            child: ScrollConfiguration(
              behavior: const _NoStretchScrollBehavior(),
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: _buildMessageList(),
              ),
            ),
          ),
          _ChatInput(
            controller: _controller,
            sending: _sending,
            onSend: _sendMessage,
          ),
        ],
      ),
    );
  }

  Widget _buildMessageList() {
    if (_loading && _messages.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _messages.isEmpty) {
      return ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 80, 16, 20),
        children: [EmptyState(text: _error!)],
      );
    }
    if (_messages.isEmpty) {
      return ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 80, 16, 20),
        children: const [
          EmptyState(
            text: 'Savolingizni yozing. Operator tez orada javob beradi.',
          ),
        ],
      );
    }
    return ListView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(
        parent: ClampingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
      itemCount: _messages.length,
      itemBuilder: (context, index) => _ChatBubble(message: _messages[index]),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.message});

  final Map<String, dynamic> message;

  @override
  Widget build(BuildContext context) {
    final fromAdmin = message['is_from_admin'] == true;
    final text = _text(message['message']);
    final image = _text(message['image']);
    final time = _chatTime(message['timestamp_ms']);
    final align = fromAdmin ? Alignment.centerLeft : Alignment.centerRight;
    final bubbleColor = fromAdmin ? Colors.white : _utsGreen;
    final textColor = fromAdmin ? _utsText : Colors.white;

    return Align(
      alignment: align,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.76,
        ),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(fromAdmin ? 4 : 18),
            bottomRight: Radius.circular(fromAdmin ? 18 : 4),
          ),
          border: fromAdmin ? Border.all(color: const Color(0xFFE6ECE9)) : null,
          boxShadow: const [
            BoxShadow(
              color: _utsCardShadow,
              blurRadius: 18,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (image != '-')
              Padding(
                padding: EdgeInsets.only(bottom: text == '-' ? 0 : 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    image,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            if (text != '-')
              Text(
                text,
                style: TextStyle(
                  color: textColor,
                  fontSize: 15,
                  height: 1.35,
                  fontWeight: FontWeight.w400,
                ),
              ),
            if (time.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                time,
                style: TextStyle(
                  color: textColor.withValues(alpha: 0.68),
                  fontSize: 11,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChatInput extends StatelessWidget {
  const _ChatInput({
    required this.controller,
    required this.sending,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(
            top: BorderSide(color: _utsGreen.withValues(alpha: 0.08)),
          ),
          boxShadow: const [
            BoxShadow(
              color: _utsCardShadow,
              blurRadius: 22,
              offset: Offset(0, -8),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                decoration: InputDecoration(
                  hintText: tr('write_message_hint'),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 48,
              height: 48,
              child: FilledButton(
                onPressed: sending ? null : onSend,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.square(48),
                  padding: EdgeInsets.zero,
                  shape: const CircleBorder(),
                ),
                child: sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 21),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _chatTime(dynamic timestampMs) {
  final raw = int.tryParse(_text(timestampMs));
  if (raw == null) return '';
  final time = DateTime.fromMillisecondsSinceEpoch(raw);
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.api,
    required this.onRegister,
    required this.onLogout,
  });

  final ApiClient api;
  final Future<void> Function() onRegister;
  final VoidCallback onLogout;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  var _lang = 'uz';
  int _refreshCounter = 0;

  @override
  void initState() {
    super.initState();
    _loadLang();
  }

  Future<void> _loadLang() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _lang = prefs.getString('app_language') ?? 'uz';
      });
    }
  }

  Future<void> _setLang(String lang) async {
    if (lang != 'uz' && lang != 'ru') return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_language', lang);
    if (appLanguage.value != lang) {
      appLanguage.value = lang;
    }
    if (mounted) {
      setState(() => _lang = lang);
    }
  }

  void _showQrDialog(BuildContext context, UserProfile profile) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: Colors.white,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                profile.fullName,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: _utsText,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: _utsGreen.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  profile.userId,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: _utsGreen,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Container(
                width: 200,
                height: 200,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE6ECE9), width: 1.5),
                ),
                child: Image.network(
                  'https://api.qrserver.com/v1/create-qr-code/?size=250x250&data=${Uri.encodeComponent(profile.userId)}',
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return const Center(child: CircularProgressIndicator());
                  },
                  errorBuilder: (context, error, stackTrace) => const Center(
                    child: Text(
                      'QR kod yuklashda xatolik',
                      style: TextStyle(color: _utsMuted, fontSize: 13),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Ushbu QR kodni yuk qabul qilish punktida ko\'rsating',
                style: TextStyle(
                  fontSize: 13,
                  color: _utsMuted,
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context),
                  style: FilledButton.styleFrom(
                    backgroundColor: _utsGreen,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(tr('close_btn'), style: const TextStyle(color: Colors.white)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.api.isLoggedIn) {
      return GuestRegisterPage(title: tr('profile_title'), onRegister: widget.onRegister);
    }

    return RefreshablePage(
      key: ValueKey(_refreshCounter),
      title: tr('profile_title'),
      showQrAction: true,
      future: () => _loadProfileMapWithFallback(widget.api),
      onQrPressed: (data) {
        if (data != null) {
          final profile = UserProfile.fromJson(_asMap(data));
          _showQrDialog(context, profile);
        }
      },
      builder: (context, data) {
        if (data == null) {
          return [
            const SizedBox(height: 80),
            EmptyState(
              text: tr('profile_not_loaded'),
            ),
          ];
        }
        final profile = UserProfile.fromJson(_asMap(data));
        return [
          _ProfileSummaryCard(profile: profile),
          _ProfileToggleAction(api: widget.api),
          _ProfileMenuAction(
            iconName: 'settings',
            title: tr('app_language'),
            subtitle: _lang == 'ru' ? 'Русский' : "O'zbekcha",
            onTap: () {
              showModalBottomSheet<void>(
                context: context,
                backgroundColor: Colors.transparent,
                builder: (context) => Container(
                  decoration: const BoxDecoration(
                    color: _utsBackground,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 12),
                      Container(
                        width: 48,
                        height: 5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD1D5DB),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                        child: Text(
                          tr('choose_language'),
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: _utsText),
                        ),
                      ),
                      ListTile(
                        title: const Text("O'zbekcha", style: TextStyle(fontSize: 18, color: _utsText)),
                        trailing: _lang == 'uz' ? const Icon(Icons.check, color: _utsGreen) : null,
                        onTap: () {
                          _setLang('uz');
                          Navigator.pop(context);
                        },
                      ),
                      ListTile(
                        title: const Text("Русский", style: TextStyle(fontSize: 18, color: _utsText)),
                        trailing: _lang == 'ru' ? const Icon(Icons.check, color: _utsGreen) : null,
                        onTap: () {
                          _setLang('ru');
                          Navigator.pop(context);
                        },
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              );
            },
          ),
          _ProfileMenuAction(
            iconName: 'passport',
            title: tr('extra_passport'),
            subtitle: '${tr('attached_passports_count')}: ${profile.additionalPassportsCount}',
            onTap: () async {
              final updated = await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AdditionalPassportsScreen(api: widget.api),
                ),
              );
              if (updated == true && mounted) {
                setState(() {
                  _refreshCounter++;
                });
              }
            },
          ),

          _ProfileMenuAction(
            iconName: 'shield',
            title: tr('privacy_policy'),
            subtitle: tr('privacy_policy_subtitle'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
            ),
          ),
          _ProfileMenuAction(
            iconName: 'question',
            title: tr('faq_title_short'),
            subtitle: tr('faq_title'),
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const FaqScreen())),
          ),
          _ProfileMenuAction(
            iconName: 'logout',
            title: tr('logout'),
            subtitle: tr('logout_subtitle'),
            destructive: true,
            onTap: () async {
              await widget.api.logout();
              widget.onLogout();
            },
          ),
          const SizedBox(height: 8),
        ];
      },
    );
  }
}

class _ProfileSummaryCard extends StatelessWidget {
  const _ProfileSummaryCard({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final fullName = profile.fullName == 'Mijoz' ? '-' : profile.fullName;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
      decoration: _homeCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const UtsIcon('badge', color: _utsGreen, size: 28),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  tr('personal_info'),
                  style: const TextStyle(
                    color: _utsGreen,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const UtsIcon('edit', color: _utsGreen, size: 26),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: Color(0xFFBFC6C3)),
          const SizedBox(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _ProfileValue(label: tr('profile_id'), value: profile.userId),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: _ProfileValue(label: tr('profile_pnfl'), value: profile.pnfl),
              ),
            ],
          ),
          const SizedBox(height: 26),
          _ProfileValue(label: tr('profile_name'), value: fullName),
          const SizedBox(height: 26),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _ProfileValue(
                  label: tr('profile_passport'),
                  value: profile.passportSeries,
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: _ProfileValue(
                  label: tr('profile_birthdate'),
                  value: profile.birthDate,
                ),
              ),
            ],
          ),
          const SizedBox(height: 26),
          _ProfileValue(label: tr('profile_phone'), value: profile.phone),
        ],
      ),
    );
  }
}

class _ProfileValue extends StatelessWidget {
  const _ProfileValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFFA6AAA8),
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value == '-' ? 'Kiritilmagan' : value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: _utsText,
            fontSize: 17,
            height: 1.25,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _ProfileToggleAction extends StatefulWidget {
  const _ProfileToggleAction({required this.api});

  final ApiClient api;

  @override
  State<_ProfileToggleAction> createState() => _ProfileToggleActionState();
}

class _ProfileToggleActionState extends State<_ProfileToggleAction> {
  var enabled = false;
  var loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final on = await FcmService.instance.isEnabled();
    if (mounted) setState(() => enabled = on);
  }

  Future<void> _onChanged(bool value) async {
    if (loading) return;
    setState(() => loading = true);
    try {
      if (value) {
        final ok = await FcmService.instance.enable();
        if (!ok) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(tr('notifications_denied'))),
            );
          }
          setState(() => enabled = false);
          return;
        }
        await _syncFcmTokenToServer(widget.api);
        if (mounted) {
          setState(() => enabled = true);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr('notifications_enabled'))),
          );
        }
      } else {
        await FcmService.instance.disable();
        try {
          await widget.api.patch(
            '/api/auth/update-fcm-token/',
            body: {'fcm_token': ''},
            auth: true,
          );
        } catch (_) {}
        if (mounted) {
          setState(() => enabled = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr('notifications_disabled'))),
          );
        }
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        constraints: const BoxConstraints(minHeight: 72),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: _homeCardDecoration(),
        child: Row(
          children: [
            UtsIcon(
              enabled ? 'bell' : 'bell_off',
              color: enabled ? _utsGreen : const Color(0xFF9EA5A2),
              size: 28,
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Text(
                tr('notifications'),
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w500),
              ),
            ),
            if (loading)
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Switch(
                value: enabled,
                activeThumbColor: _utsGreen,
                onChanged: _onChanged,
              ),
          ],
        ),
      ),
    );
  }
}

class _ProfileMenuAction extends StatelessWidget {
  const _ProfileMenuAction({
    required this.iconName,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.destructive = false,
  });

  final String iconName;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? const Color(0xFFB42318) : _utsGreen;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _TapSurface(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 66),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: _homeCardDecoration(),
          child: Row(
            children: [
              UtsIconBadge(
                name: iconName,
                size: 42,
                iconSize: 21,
                color: color,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: destructive ? color : _utsText,
                        fontSize: 18,
                        height: 1.15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _utsMuted,
                        fontSize: 14,
                        height: 1.2,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              UtsIcon('chevron', color: color, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class UpdatePassportScreen extends StatefulWidget {
  const UpdatePassportScreen({
    super.key,
    required this.api,
    required this.profile,
  });

  final ApiClient api;
  final UserProfile profile;

  @override
  State<UpdatePassportScreen> createState() => _UpdatePassportScreenState();
}

class _UpdatePassportScreenState extends State<UpdatePassportScreen> {
  late final TextEditingController _passport;
  late final TextEditingController _pnfl;
  late final TextEditingController _phone;
  var _loading = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _passport = TextEditingController(
      text: widget.profile.passportSeries == '-'
          ? ''
          : widget.profile.passportSeries,
    );
    _pnfl = TextEditingController(
      text: widget.profile.pnfl == '-' ? '' : widget.profile.pnfl,
    );
    _phone = TextEditingController(
      text: widget.profile.phone == '-' ? '' : widget.profile.phone,
    );
  }

  @override
  void dispose() {
    _passport.dispose();
    _pnfl.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      final data = await widget.api.patch(
        '/api/auth/update/',
        body: {
          'passport_series': _passport.text.trim().toUpperCase(),
          'jshshir': _pnfl.text.trim(),
          'phone': _phone.text.trim(),
        },
      );
      if (data is Map<String, dynamic>) {
        await saveCachedProfile(data);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('passport_updated'))),
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _message = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('new_passport'))),
      body: ScrollConfiguration(
        behavior: const _NoStretchScrollBehavior(),
        child: ListView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _InfoCard(
              iconName: 'passport',
              title: tr('passport_info'),
              subtitle: tr('passport_update_subtitle'),
            ),
            TextField(
              controller: _passport,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: tr('passport_series_label'),
                hintText: 'AA1234567',
                prefixIcon: Padding(
                  padding: EdgeInsets.all(12),
                  child: UtsIcon('passport', color: _utsMuted, size: 22),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pnfl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: tr('pnfl_label'),
                hintText: tr('pnfl_hint'),
                prefixIcon: Padding(
                  padding: EdgeInsets.all(12),
                  child: UtsIcon('lock', color: _utsMuted, size: 22),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: tr('phone_label'),
                hintText: '+998901234567',
                prefixIcon: Padding(
                  padding: EdgeInsets.all(12),
                  child: UtsIcon('contacts', color: _utsMuted, size: 22),
                ),
              ),
            ),
            if (_message != null) ...[
              const SizedBox(height: 12),
              Text(_message!, style: const TextStyle(color: Color(0xFFB42318))),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _loading ? null : _save,
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const UtsIcon('verified', color: Colors.white, size: 20),
              label: Text(_loading ? tr('saving') : tr('save_btn')),
            ),
          ],
        ),
      ),
    );
  }
}

class AdditionalPassportsScreen extends StatefulWidget {
  const AdditionalPassportsScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<AdditionalPassportsScreen> createState() => _AdditionalPassportsScreenState();
}

class _AdditionalPassportsScreenState extends State<AdditionalPassportsScreen> {
  late Future<List<dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _loadPassports();
  }

  void _loadPassports() {
    setState(() {
      _future = widget.api.get('/api/auth/passports/').then((res) {
        if (res is List) {
          return res;
        }
        return [];
      });
    });
  }

  Future<void> _deletePassport(int id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('confirm_delete')),
        content: Text(tr('confirm_delete_passport')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('no_btn'), style: const TextStyle(color: _utsMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('yes_btn'), style: const TextStyle(color: Color(0xFFB42318))),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await widget.api.delete('/api/auth/passports/$id/');
      _loadPassports();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('passport_deleted'))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${tr('error_short')}: $e')),
        );
      }
    }
  }

  void _showImageDialog(String title, String url) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              title: Text(title, style: const TextStyle(fontSize: 16)),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                )
              ],
            ),
            InteractiveViewer(
              child: Image.network(
                _absoluteMediaUrl(url),
                fit: BoxFit.contain,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return const Padding(
                    padding: EdgeInsets.all(20.0),
                    child: CircularProgressIndicator(),
                  );
                },
                errorBuilder: (context, error, stackTrace) => Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Text(tr('image_upload_error')),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        Navigator.pop(context, true);
      },
      child: Scaffold(
        backgroundColor: _utsBackground,
        appBar: AppBar(
          backgroundColor: _utsBackground,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(
            tr('add_passport_title'),
            style: const TextStyle(
              color: _utsText,
              fontWeight: FontWeight.w700,
              fontSize: 22,
            ),
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: _utsText),
            onPressed: () => Navigator.pop(context, true),
          ),
        ),
        body: FutureBuilder<List<dynamic>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(child: Text('${tr('error_short')}: ${snapshot.error}'));
            }
            final list = snapshot.data ?? [];
            if (list.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const UtsIconBadge(name: 'passport', size: 64, iconSize: 32),
                      const SizedBox(height: 16),
                      Text(
                        tr('no_passports_yet'),
                        style: const TextStyle(fontSize: 16, color: _utsMuted),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: () async {
                          final added = await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => AddPassportFormScreen(api: widget.api),
                            ),
                          );
                          if (added == true) {
                            _loadPassports();
                          }
                        },
                        icon: const Icon(Icons.add),
                        label: Text(tr('add_passport_btn')),
                      )
                    ],
                  ),
                ),
              );
            }

            return ScrollConfiguration(
              behavior: const _NoStretchScrollBehavior(),
              child: ListView.builder(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final p = Map<String, dynamic>.from(list[index] as Map);
                  final id = p['id'] as int;
                  final series = _text(p['passport_series']);
                  final pnfl = _text(p['pnfl']);
                  final phone = _text(p['phone']);
                  final frontImg = _text(p['passport_image']);
                  final backImg = _text(p['passport_image2']);

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE6ECE9)),
                    ),
                    child: Stack(
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              series,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: _utsText,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (pnfl.isNotEmpty && pnfl != '-') ...[
                              Text(
                                '${tr('jshshir_pnfl')}: $pnfl',
                                style: const TextStyle(color: _utsMuted, fontSize: 14),
                              ),
                              const SizedBox(height: 4),
                            ],
                            if (phone.isNotEmpty && phone != '-') ...[
                              Text(
                                '${tr('profile_phone')} $phone',
                                style: const TextStyle(color: _utsMuted, fontSize: 14),
                              ),
                              const SizedBox(height: 12),
                            ],
                            Row(
                              children: [
                                if (frontImg.isNotEmpty && frontImg != '-')
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 4.0),
                                      child: OutlinedButton.icon(
                                        onPressed: () => _showImageDialog('Oldi tomoni', frontImg),
                                        icon: const Icon(Icons.image, size: 16),
                                        label: Text(tr('passport_front_short'), style: const TextStyle(fontSize: 12)),
                                      ),
                                    ),
                                  ),
                                if (backImg.isNotEmpty && backImg != '-')
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.only(left: 4.0),
                                      child: OutlinedButton.icon(
                                        onPressed: () => _showImageDialog('Orqa tomoni', backImg),
                                        icon: const Icon(Icons.image, size: 16),
                                        label: Text(tr('passport_back_short'), style: const TextStyle(fontSize: 12)),
                                      ),
                                    ),
                                  ),
                              ],
                            )
                          ],
                        ),
                        Positioned(
                          top: 0,
                          right: 0,
                          child: IconButton(
                            icon: const Icon(Icons.delete_outline, color: Color(0xFFB42318)),
                            onPressed: () => _deletePassport(id),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        ),
        floatingActionButton: FutureBuilder<List<dynamic>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.hasData && snapshot.data!.isNotEmpty) {
              return FloatingActionButton.extended(
                backgroundColor: _utsGreen,
                onPressed: () async {
                  final added = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AddPassportFormScreen(api: widget.api),
                    ),
                  );
                  if (added == true) {
                    _loadPassports();
                  }
                },
                icon: const Icon(Icons.add, color: Colors.white),
                label: Text(tr('add_new'), style: const TextStyle(color: Colors.white)),
              );
            }
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }
}

class AddPassportFormScreen extends StatefulWidget {
  const AddPassportFormScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<AddPassportFormScreen> createState() => _AddPassportFormScreenState();
}

class _AddPassportFormScreenState extends State<AddPassportFormScreen> {
  final _passport = TextEditingController();
  final _pnfl = TextEditingController();
  final _phone = TextEditingController(text: '+998');
  File? _front;
  File? _back;
  var _loading = false;
  String? _message;

  @override
  void dispose() {
    _passport.dispose();
    _pnfl.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _pick(bool front) async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 82,
    );
    if (picked == null) return;
    setState(() {
      if (front) {
        _front = File(picked.path);
      } else {
        _back = File(picked.path);
      }
    });
  }

  Future<void> _save() async {
    final series = _passport.text.trim().toUpperCase();
    if (series.length < 9) {
      setState(() => _message = tr('passport_series_format_error'));
      return;
    }
    if (_pnfl.text.trim().length != 14) {
      setState(() => _message = 'PNFL 14 xonali bo\'lishi shart');
      return;
    }
    if (_front == null || _back == null) {
      setState(() => _message = tr('passport_photos_required'));
      return;
    }

    setState(() {
      _loading = true;
      _message = null;
    });

    try {
      final files = <String, File>{
        'passport_front': _front!,
        'passport_back': _back!,
      };
      await widget.api.postMultipart(
        '/api/auth/passports/',
        fields: {
          'passport_series': series,
          'pnfl': _pnfl.text.trim(),
          'phone': _phone.text.trim(),
        },
        files: files,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('passport_added'))),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _message = e.toString();
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _utsBackground,
      appBar: AppBar(title: Text(tr('new_passport'))),
      body: ScrollConfiguration(
        behavior: const _NoStretchScrollBehavior(),
        child: ListView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _InfoCard(
              iconName: 'passport',
              title: tr('extra_passport'),
              subtitle: tr('extra_passport_subtitle'),
            ),
            TextField(
              controller: _passport,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: tr('passport_series_label'),
                hintText: 'AA1234567',
                prefixIcon: Padding(
                  padding: EdgeInsets.all(12),
                  child: UtsIcon('passport', color: _utsMuted, size: 22),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pnfl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: tr('pnfl_label'),
                hintText: tr('pnfl_hint'),
                prefixIcon: Padding(
                  padding: EdgeInsets.all(12),
                  child: UtsIcon('lock', color: _utsMuted, size: 22),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: tr('phone_label'),
                hintText: '+998901234567',
                prefixIcon: Padding(
                  padding: EdgeInsets.all(12),
                  child: UtsIcon('contacts', color: _utsMuted, size: 22),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _PassportUploadBox(
                    label: tr('passport_front_side'),
                    file: _front,
                    onTap: () => _pick(true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _PassportUploadBox(
                    label: tr('passport_back_side'),
                    file: _back,
                    onTap: () => _pick(false),
                  ),
                ),
              ],
            ),
            if (_message != null) ...[
              const SizedBox(height: 12),
              Text(_message!, style: const TextStyle(color: Color(0xFFB42318))),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _loading ? null : _save,
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const UtsIcon('verified', color: Colors.white, size: 20),
              label: Text(_loading ? tr('saving') : tr('save_btn')),
            ),
          ],
        ),
      ),
    );
  }
}

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SimpleInfoScreen(
      title: tr('privacy_policy'),
      body:
          'UTS Logistic — “SADIKO EXPRESS” MCHJ\n\n'
          'UTS Logistic mijozlarning shaxsiy ma’lumotlari maxfiyligini hurmat qiladi va ularni himoya qilish choralarini ko‘radi.\n\n'
          'Kompaniya xizmat ko‘rsatish jarayonida ism-familiya, telefon raqami, manzil, mijoz kodi, yuk ma’lumotlari, trek raqami, to‘lov ma’lumotlari hamda sayt, Telegram bot yoki mobil ilovadan foydalanishga oid texnik ma’lumotlarni yig‘ishi mumkin.\n\n'
          'Ushbu ma’lumotlar quyidagi maqsadlarda ishlatiladi:\n\n'
          '• mijozni ro‘yxatdan o‘tkazish;\n'
          '• yuklarni qabul qilish va yetkazib berish;\n'
          '• to‘lovlarni hisoblash;\n'
          '• yuk holati haqida xabar berish;\n'
          '• bojxona va logistika xizmatlarini amalga oshirish;\n'
          '• mijoz murojaatlarini ko‘rib chiqish;\n'
          '• xizmatlar sifatini yaxshilash.\n\n'
          'Zarur hollarda ma’lumotlar omborlar, tashuvchilar, kuryerlik xizmatlari, bojxona organlari, banklar va boshqa hamkor tashkilotlarga faqat xizmatni bajarish uchun zarur miqdorda taqdim etilishi mumkin.\n\n'
          'Kompaniya mijozlarning shaxsiy ma’lumotlarini sotmaydi va ruxsatsiz uchinchi shaxslarga bermaydi.\n\n'
          'Ma’lumotlar noqonuniy foydalanish, yo‘qotish yoki oshkor etilishdan himoyalangan holda saqlanadi.\n\n'
          'Foydalanuvchi o‘z ma’lumotlarini ko‘rish, tuzatish, o‘chirishni talab qilish yoki reklama xabarlarini olishdan voz kechish huquqiga ega.\n\n'
          'Kompaniya ushbu Maxfiylik siyosatiga o‘zgartirish kiritishi mumkin. Yangilangan siyosat rasmiy sayt, Telegram bot yoki mobil ilovada e’lon qilinadi.\n\n'
          'Aloqa uchun:\n\n'
          '“SADIKO EXPRESS” MCHJ — UTS Logistic\n'
          'Telefon: +998771013200\n'
          'Elektron pochta: utscargologistic@gmail.com',
    );
  }
}

class FaqScreen extends StatelessWidget {
  const FaqScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('faq_title_short'))),
      body: ScrollConfiguration(
        behavior: const _NoStretchScrollBehavior(),
        child: ListView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _InfoCard(
              iconName: 'warehouse',
              title: tr('faq_warehouse_id'),
              subtitle: tr('faq_warehouse_id_body'),
            ),
            _InfoCard(
              iconName: 'orders',
              title: tr('faq_orders_when'),
              subtitle: tr('faq_orders_when_body'),
            ),
            _InfoCard(
              iconName: 'contacts',
              title: tr('faq_need_help'),
              subtitle: tr('faq_need_help_body'),
            ),
          ],
        ),
      ),
    );
  }
}

class RefreshablePage extends StatefulWidget {
  const RefreshablePage({
    super.key,
    required this.title,
    required this.future,
    required this.builder,
    this.showQrAction = false,
    this.onQrPressed,
  });

  final String title;
  final Future<dynamic> Function() future;
  final List<Widget> Function(BuildContext, dynamic) builder;
  final bool showQrAction;
  final void Function(dynamic data)? onQrPressed;

  @override
  State<RefreshablePage> createState() => _RefreshablePageState();
}

class _RefreshablePageState extends State<RefreshablePage> {
  late Future<dynamic> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.future();
  }

  Future<void> _refresh() async {
    final nextFuture = widget.future();
    setState(() {
      _future = nextFuture;
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<dynamic>(
      future: _future,
      builder: (context, snapshot) {
        final hasData = snapshot.connectionState == ConnectionState.done && !snapshot.hasError && snapshot.data != null;

        return Scaffold(
          appBar: AppBar(
            toolbarHeight: 56,
            titleSpacing: 16,
            title: Text(widget.title),
            actions: widget.showQrAction && hasData
                ? [
                    Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: GestureDetector(
                        onTap: () {
                          if (widget.onQrPressed != null) {
                            widget.onQrPressed!(snapshot.data);
                          }
                        },
                        child: const UtsIcon('qr', color: _utsGreen, size: 28),
                      ),
                    ),
                  ]
                : null,
          ),
          body: ScrollConfiguration(
            behavior: const _NoStretchScrollBehavior(),
            child: _buildBody(context, snapshot),
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, AsyncSnapshot<dynamic> snapshot) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const Center(child: CircularProgressIndicator());
    }
    if (snapshot.hasError) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: ClampingScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          children: [EmptyState(text: snapshot.error.toString())],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        children: widget.builder(context, snapshot.data),
      ),
    );
  }
}

class DashboardBottomSheet extends StatefulWidget {
  const DashboardBottomSheet({
    super.key,
    required this.title,
    required this.builder,
    this.future,
  });

  final String title;
  final Future<dynamic> Function()? future;
  final List<Widget> Function(BuildContext, dynamic) builder;

  @override
  State<DashboardBottomSheet> createState() => _DashboardBottomSheetState();
}

class _DashboardBottomSheetState extends State<DashboardBottomSheet> {
  Future<dynamic>? _future;

  @override
  void initState() {
    super.initState();
    _future = widget.future?.call();
  }

  Future<void> _refresh() async {
    final futureFactory = widget.future;
    if (futureFactory == null) return;
    final nextFuture = futureFactory();
    setState(() {
      _future = nextFuture;
    });
    await nextFuture;
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.85;
    final future = _future;

    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: const BoxDecoration(
          color: _utsBackground,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 24,
              offset: Offset(0, -6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 48,
              height: 5,
              decoration: BoxDecoration(
                color: const Color(0xFFD1D5DB),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        color: _utsText,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const UtsIcon('close', color: _utsMuted, size: 22),
                  ),
                ],
              ),
            ),
            Flexible(
              child: future == null
                  ? ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                      children: widget.builder(context, null),
                    )
                  : FutureBuilder<dynamic>(
                      future: future,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 48),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        if (snapshot.hasError) {
                          return ListView(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                            children: [
                              EmptyState(text: snapshot.error.toString()),
                              const SizedBox(height: 12),
                              FilledButton(
                                onPressed: _refresh,
                                child: Text(tr('retry')),
                              ),
                            ],
                          );
                        }
                        return RefreshIndicator(
                          onRefresh: _refresh,
                          child: ListView(
                            shrinkWrap: true,
                            physics: const AlwaysScrollableScrollPhysics(
                              parent: ClampingScrollPhysics(),
                            ),
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                            children: widget.builder(context, snapshot.data),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

List<Widget> _buildContactsContent(BuildContext context, dynamic data) {
  final contact = _nestedMap(_asMap(data), 'contact');
  final phone = _text(contact['phone']);
  final telegram = _text(contact['telegram']);
  final instagram = _text(contact['instagram']);
  return [
    _ActionInfoCard(
      iconName: 'contacts',
      title: tr('main_phone'),
      subtitle: phone,
      onTap: phone == '-' ? null : () => openPhone(phone),
    ),
    _ActionInfoCard(
      iconName: 'telegram_logo',
      title: 'Telegram',
      subtitle: telegram,
      onTap: telegram == '-'
          ? null
          : () => openExternalUrl(
              telegram.startsWith('http') ? telegram : 'https://t.me/$telegram',
            ),
    ),
    _ActionInfoCard(
      iconName: 'instagram_logo',
      title: 'Instagram',
      subtitle: instagram,
      onTap: instagram == '-'
          ? null
          : () => openExternalUrl(
              instagram.startsWith('http')
                  ? instagram
                  : 'https://instagram.com/$instagram',
            ),
    ),
  ];
}

List<Widget> _buildPricesContent(BuildContext context, dynamic data) {
  return _priceCardsFromServices(data);
}

List<Widget> _priceCardsFromServices(dynamic data) {
  final map = _asMap(data);
  final rawGroups = map['price_groups'];
  final List<Map<String, dynamic>> groups = [];
  if (rawGroups is List) {
    for (final item in rawGroups) {
      if (item is Map) {
        groups.add(Map<String, dynamic>.from(item));
      }
    }
  }
  if (groups.isNotEmpty) {
    return [
      for (final group in groups)
        _PriceCard(
          iconName: _priceIconFor(group),
          title: _priceTitleFor(group),
          block: group,
          children: _priceChildrenFromGroup(group),
        ),
    ];
  }

  final rawList = map['prices'];
  final List<Map<String, dynamic>> items = [];
  if (rawList is List) {
    for (final item in rawList) {
      if (item is Map) {
        items.add(Map<String, dynamic>.from(item));
      }
    }
  }
  if (items.isEmpty) {
    final avia = _nestedMap(map, 'Xitoy_AVIA');
    final avto = _nestedMap(map, 'Xitoy_AVTO');
    if (avia.isNotEmpty) {
      items.add({
        'name': tr('avia_price'),
        'title': 'Avia',
        'transport': 'Avia',
        'price': avia['price'],
        'term': avia['term'] ?? '3-7',
        'icon': 'flight',
      });
    }
    if (avto.isNotEmpty) {
      items.add({
        'name': tr('avto_price'),
        'title': 'Avto',
        'transport': 'Avto',
        'price': avto['price'],
        'term': avto['term'] ?? '15-20',
        'icon': 'truck',
      });
    }
  }
  // Flat listni guruhlash (eski API fallback)
  final byTransport = <String, Map<String, dynamic>>{};
  final order = <String>[];
  for (final item in items) {
    final transport = _text(item['transport']).isNotEmpty && _text(item['transport']) != '-'
        ? _text(item['transport'])
        : (_text(item['title']) != '-' ? _text(item['title']) : _text(item['name']));
    final key = transport.toLowerCase().contains('avto')
        ? 'Avto'
        : (transport.toLowerCase().contains('avia') ? 'Avia' : transport);
    if (!byTransport.containsKey(key)) {
      order.add(key);
      byTransport[key] = {
        ...item,
        'transport': key,
        'title': key,
        'children': <Map<String, dynamic>>[],
      };
    }
    final turi = _priceTypeFor(item);
    if (turi.isEmpty) {
      byTransport[key]!['price'] = item['price'];
      byTransport[key]!['description'] = item['description'];
      byTransport[key]!['term'] = item['term'];
      byTransport[key]!['icon'] = item['icon'];
    } else {
      (byTransport[key]!['children'] as List).add(item);
    }
  }
  return [
    for (final key in order)
      _PriceCard(
        iconName: _priceIconFor(byTransport[key]!),
        title: _priceTitleFor(byTransport[key]!),
        block: byTransport[key],
        children: _priceChildrenFromGroup(byTransport[key]!),
      ),
  ];
}

List<Map<String, String>> _priceChildrenFromGroup(Map<String, dynamic> group) {
  final raw = group['children'];
  if (raw is! List) return const [];
  final out = <Map<String, String>>[];
  for (final child in raw) {
    if (child is! Map) continue;
    final map = Map<String, dynamic>.from(child);
    final name = _priceTypeFor(map);
    final label = name.isNotEmpty ? name : _text(map['name']);
    final price = _text(map['price_display']);
    final clean = price != '-'
        ? price
        : (_text(map['price']) == '-' ? '-' : '\$${_text(map['price']).replaceAll(r'$', '').trim()}');
    if (label == '-' && clean == '-') continue;
    out.add({'name': label == '-' ? 'Tur' : label, 'price': clean});
  }
  return out;
}

String _priceIconFor(Map<String, dynamic> item) {
  final icon = _text(item['icon']);
  if (icon != '-') return icon;
  final name = _text(item['name']).toLowerCase();
  final isBrand = name.contains('brend') ||
      name.contains('brand') ||
      name.contains('seriya') ||
      name.contains('series');
  final isAvia = name.contains('avia');
  final isAvto = name.contains('avto') || name.contains('auto');
  if (isBrand && !isAvia && !isAvto) return 'star';
  if (isAvia) return 'flight';
  if (isAvto) return 'truck';
  return 'price';
}

String _priceTitleFor(Map<String, dynamic> item) {
  final transport = _text(item['transport']);
  if (transport != '-') {
    final low = transport.toLowerCase();
    if (low.contains('avia')) return tr('avia_price');
    if (low.contains('avto') || low.contains('auto')) return tr('avto_price');
    return transport;
  }
  final title = _text(item['title']);
  if (title != '-') {
    final low = title.toLowerCase();
    if (low.contains('avia')) return tr('avia_price');
    if (low.contains('avto') || low.contains('auto')) return tr('avto_price');
    return title;
  }
  final name = _text(item['name']);
  if (name == '-') return tr('prices');
  final low = name.toLowerCase();
  if (low.contains('avia')) return tr('avia_price');
  if (low.contains('avto') || low.contains('auto')) return tr('avto_price');
  return name;
}

String _priceTypeFor(Map<String, dynamic> item) {
  final turi = _text(item['turi']);
  if (turi != '-' && turi.isNotEmpty) return turi;
  // Eski API: nomdan turini ajratish ("Brend Avia")
  final name = _text(item['name']);
  if (name == '-') return '';
  final low = name.toLowerCase();
  var token = '';
  if (low.contains('avto')) {
    token = 'avto';
  } else if (low.contains('auto')) {
    token = 'auto';
  } else if (low.contains('avia')) {
    token = 'avia';
  }
  if (token.isEmpty) return '';
  final idx = low.lastIndexOf(token);
  if (idx <= 0) return '';
  return name.substring(0, idx).trim().replaceAll(RegExp(r'[\-–—|/\\]+$'), '').trim();
}

List<Widget> _buildCuratorPointsContent(BuildContext context, dynamic data) {
  final map = _asMap(data);
  final students = (map['students'] as List?) ?? [];
  return [
    _InfoCard(
      iconName: 'users',
      title: tr('students_label'),
      subtitle: '${map['students_count'] ?? 0} ${tr('students_count_unit')}',
    ),
    _InfoCard(
      iconName: 'warehouse',
      title: tr('cargo_weight_label'),
      subtitle: '${map['total_kg'] ?? 0} kg',
    ),
    _InfoCard(
      iconName: 'money',
      title: tr('total_amount'),
      subtitle: '\$${map['total_usd'] ?? 0}',
    ),
    const SizedBox(height: 12),
          Text(
            tr('added_students'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          if (students.isEmpty)
            EmptyState(text: tr('no_students_yet'))
    else
      ...students.map((item) {
        final s = Map<String, dynamic>.from(item as Map);
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: _utsGreen,
              child: UtsIcon('profile', color: Colors.white, size: 20),
            ),
            title: Text(_text(s['full_name'])),
            subtitle: Text('ID: ${_text(s['user_id'])}'),
          ),
        );
      }),
  ];
}

List<Widget> _buildPointsInfoContent([String display = 'U-0']) {
  return [
    _InfoCard(iconName: 'star', title: tr('current_points'), subtitle: display),
    const SizedBox(height: 12),
    BallTierProgressCard(balls: parseBallAmount(display)),
  ];
}

int parseBallAmount(String display) {
  final raw = display.replaceAll(RegExp(r'[^0-9]'), '');
  return int.tryParse(raw) ?? 0;
}

class BallTierInfo {
  const BallTierInfo({
    required this.keyName,
    required this.emoji,
    required this.min,
    required this.max,
    required this.color,
  });

  final String keyName;
  final String emoji;
  final int min;
  final int max; // inclusive; VIP uses a large max
  final Color color;

  String get title => tr(keyName);
}

const _ballTiers = <BallTierInfo>[
  BallTierInfo(
    keyName: 'ball_tier_bronze',
    emoji: '🟤',
    min: 0,
    max: 19999,
    color: Color(0xFFB45309),
  ),
  BallTierInfo(
    keyName: 'ball_tier_silver',
    emoji: '⚪',
    min: 20000,
    max: 39999,
    color: Color(0xFF64748B),
  ),
  BallTierInfo(
    keyName: 'ball_tier_gold',
    emoji: '🟡',
    min: 40000,
    max: 59999,
    color: Color(0xFFCA8A04),
  ),
  BallTierInfo(
    keyName: 'ball_tier_platinum',
    emoji: '💎',
    min: 60000,
    max: 99999,
    color: Color(0xFF0EA5E9),
  ),
  BallTierInfo(
    keyName: 'ball_tier_vip',
    emoji: '👑',
    min: 100000,
    max: 1000000000,
    color: Color(0xFF7C3AED),
  ),
];

BallTierInfo ballTierFor(int balls) {
  for (final tier in _ballTiers.reversed) {
    if (balls >= tier.min) return tier;
  }
  return _ballTiers.first;
}

int ballNextThreshold(int balls) {
  final tier = ballTierFor(balls);
  final idx = _ballTiers.indexOf(tier);
  if (idx < 0 || idx >= _ballTiers.length - 1) return tier.min;
  return _ballTiers[idx + 1].min;
}

String formatBallNumber(int n) {
  final s = n.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final fromEnd = s.length - i;
    buf.write(s[i]);
    if (fromEnd > 1 && fromEnd % 3 == 1) buf.write(' ');
  }
  return buf.toString();
}

class BallTierProgressCard extends StatefulWidget {
  const BallTierProgressCard({super.key, required this.balls});

  final int balls;

  @override
  State<BallTierProgressCard> createState() => _BallTierProgressCardState();
}

class _BallTierProgressCardState extends State<BallTierProgressCard> {
  bool _tiersExpanded = false;

  @override
  Widget build(BuildContext context) {
    final balls = widget.balls;
    final tier = ballTierFor(balls);
    final isMax = tier.keyName == 'ball_tier_vip';
    final next = isMax ? balls : ballNextThreshold(balls);
    final progressStart = isMax ? tier.min : (tier.keyName == 'ball_tier_bronze' ? 0 : tier.min);
    final progressEnd = isMax ? balls : next;
    final span = (progressEnd - progressStart).clamp(1, 1000000000);
    final currentInSpan = (balls - progressStart).clamp(0, span);
    final progress = currentInSpan / span;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE3ECEA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(tier.emoji, style: const TextStyle(fontSize: 28)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('ball_status'),
                      style: const TextStyle(fontSize: 12, color: _utsMuted, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${tier.emoji} ${tier.title}',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: tier.color,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            isMax ? tr('ball_max_level') : tr('ball_next_level'),
            style: const TextStyle(fontSize: 13, color: _utsMuted, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: progress.clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 1600),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) {
              final shown = isMax
                  ? (balls * value).round()
                  : (progressStart + span * value).round().clamp(0, progressEnd);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: value,
                      minHeight: 12,
                      backgroundColor: const Color(0xFFEEF2F1),
                      color: tier.color,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        formatBallNumber(shown),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: tier.color,
                        ),
                      ),
                      Text(
                        isMax ? formatBallNumber(balls) : formatBallNumber(progressEnd),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _utsMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: () => setState(() => _tiersExpanded = !_tiersExpanded),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('ball_tiers_list'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _utsText,
                      ),
                    ),
                  ),
                  Icon(
                    _tiersExpanded ? Icons.expand_less : Icons.expand_more,
                    color: _utsMuted,
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox(width: double.infinity, height: 0),
            secondChild: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                children: _ballTiers.map((t) {
                  final active = t.keyName == tier.keyName;
                  final range = t.keyName == 'ball_tier_vip'
                      ? '${formatBallNumber(t.min)}+'
                      : '${formatBallNumber(t.min)}–${formatBallNumber(t.max)}';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Text(t.emoji, style: const TextStyle(fontSize: 16)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${t.title} — $range',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                              color: active ? t.color : _utsText,
                            ),
                          ),
                        ),
                        if (active)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: t.color.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              tr('ball_status'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: t.color,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
            crossFadeState:
                _tiersExpanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 220),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.iconName,
    required this.title,
    required this.subtitle,
  });

  final String iconName;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        child: Row(
          children: [
            SizedBox(
              width: 46,
              child: UtsIconBadge(
                name: iconName,
                size: 40,
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [_utsGreenSoft, _utsGreen],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w500,
                      color: _utsText,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 17, color: _utsMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PriceCard extends StatelessWidget {
  const _PriceCard({
    required this.iconName,
    required this.title,
    this.block,
    this.children = const [],
  });

  final String iconName;
  final String title;
  final Map<String, dynamic>? block;
  final List<Map<String, String>> children;

  @override
  Widget build(BuildContext context) {
    final price = block == null || block!.isEmpty ? '-' : _text(block!['price']);
    final rawTerm = block == null || block!.isEmpty ? '-' : _text(block!['term']);
    final description = block == null || block!.isEmpty
        ? ''
        : _text(block!['description']);
    final term = (rawTerm == '-' || rawTerm.isEmpty) ? null : rawTerm;
    final cleanPrice = price.replaceAll(r'$', '').trim();
    final priceText = cleanPrice == '-' || cleanPrice.isEmpty ? '-' : '\$$cleanPrice';
    final termText = term == null ? null : '$term kun';
    final subtitle = (description.isNotEmpty && description != '-')
        ? description
        : '1kg uchun';

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 46,
                  child: UtsIconBadge(
                    name: iconName,
                    size: 40,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [_utsGreenSoft, _utsGreen],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: _utsText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(fontSize: 13, color: _utsMuted),
                      ),
                      if (termText != null)
                        Text(
                          termText,
                          style: const TextStyle(fontSize: 12, color: _utsMuted),
                        ),
                    ],
                  ),
                ),
                Text(
                  priceText,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: _utsGreen,
                  ),
                ),
              ],
            ),
            if (children.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (final child in children)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FA),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE6ECE9)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          child['name'] ?? '',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _utsMuted,
                          ),
                        ),
                      ),
                      Text(
                        child['price'] ?? '',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: _utsGreen,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _UtsBottomNav extends StatelessWidget {
  const _UtsBottomNav({required this.selectedIndex, required this.onSelected});

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final items = [
      _UtsNavItem('home', tr('nav_home')),
      _UtsNavItem('orders', tr('nav_cargo')),
      _UtsNavItem('chat', tr('nav_help')),
      _UtsNavItem('profile', tr('nav_profile')),
    ];

    return SafeArea(
      top: false,
      child: Container(
        height: 82,
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(
            top: BorderSide(color: _utsGreen.withValues(alpha: 0.06)),
          ),
          boxShadow: const [
            BoxShadow(
              color: _utsCardShadow,
              blurRadius: 24,
              offset: Offset(0, -6),
            ),
          ],
        ),
        child: Row(
          children: [
            for (var index = 0; index < items.length; index++)
              Expanded(
                child: _UtsNavButton(
                  item: items[index],
                  selected: selectedIndex == index,
                  onTap: () => onSelected(index),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _UtsNavItem {
  const _UtsNavItem(this.iconName, this.label);

  final String iconName;
  final String label;
}

class _UtsNavButton extends StatelessWidget {
  const _UtsNavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _UtsNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? _utsGreen : _utsMuted;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: selected ? const Color(0xFFD7EEE8) : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: UtsIcon(
              item.iconName,
              color: color,
              size: selected ? 18 : 20,
              strokeWidth: selected ? 2.0 : 1.7,
              active: selected,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 14,
              letterSpacing: 0,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 60),
      child: Center(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFF6B7280)),
        ),
      ),
    );
  }
}

class SimpleInfoScreen extends StatelessWidget {
  const SimpleInfoScreen({super.key, required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            body,
            style: const TextStyle(fontSize: 17, height: 1.5, color: _utsText),
          ),
        ],
      ),
    );
  }
}

class ProhibitedItemsScreen extends StatefulWidget {
  const ProhibitedItemsScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<ProhibitedItemsScreen> createState() => _ProhibitedItemsScreenState();
}

class _ProhibitedItemsScreenState extends State<ProhibitedItemsScreen> {
  var _lang = 'uz';
  late Future<dynamic> _future;

  @override
  void initState() {
    super.initState();
    _loadLang();
    _future = widget.api.get('/api/services/prohibited-items/', auth: false);
  }

  Future<void> _loadLang() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _lang = prefs.getString('app_language') ?? 'uz';
      });
    }
  }

  Future<void> _refresh() async {
    final next = widget.api.get('/api/services/prohibited-items/', auth: false);
    setState(() => _future = next);
    await next;
  }

  static const _listPhysics = AlwaysScrollableScrollPhysics(
    parent: ClampingScrollPhysics(),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _utsBackground,
      appBar: AppBar(
        backgroundColor: _utsBackground,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          _lang == 'ru' ? 'Запрещённые товары' : 'Taqiqlangan buyumlar',
          style: const TextStyle(
            color: _utsText,
            fontWeight: FontWeight.w700,
            fontSize: 22,
          ),
        ),
      ),
      body: ScrollConfiguration(
        behavior: const _NoStretchScrollBehavior(),
        child: FutureBuilder<dynamic>(
          future: _future,
          builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: _listPhysics,
                children: [EmptyState(text: snapshot.error.toString())],
              ),
            );
          }
          final map = _asMap(snapshot.data);
          final items = _extractList(map['items']);
          final note = _lang == 'ru'
              ? _text(map['note_ru'])
              : _text(map['note_uz']);
          if (items.isEmpty) {
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: _listPhysics,
                children: [
                  EmptyState(text: tr('no_data_yet')),
                ],
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: _listPhysics,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              children: [
                for (final item in items)
                  Builder(
                    builder: (context) {
                      final itemMap = Map<String, dynamic>.from(item as Map);
                      final titleUz = _text(itemMap['title_uz']);
                      final titleRu = _text(itemMap['title_ru']);
                      final title = _lang == 'ru'
                          ? (titleRu == '-' ? titleUz : titleRu)
                          : titleUz;
                      return _ProhibitedItemCard(
                        title: title,
                        matchTitle: titleUz == '-' ? title : titleUz,
                        iconUrl: _absoluteMediaUrl(
                          itemMap['icon_url']?.toString(),
                        ),
                        iconSvg: _text(itemMap['icon_svg'] ?? ''),
                      );
                    },
                  ),
                if (note != '-')
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF1F2),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFFECDD3)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SvgPicture.asset(
                          'assets/svg/ic_warning.svg',
                          width: 22,
                          height: 22,
                          colorFilter: const ColorFilter.mode(
                            _utsGreen,
                            BlendMode.srcIn,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            note,
                            style: const TextStyle(
                              fontSize: 15,
                              height: 1.45,
                              color: _utsText,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
      ),
    );
  }
}

class _ProhibitedItemCard extends StatelessWidget {
  const _ProhibitedItemCard({
    required this.title,
    required this.matchTitle,
    required this.iconUrl,
    required this.iconSvg,
  });

  final String title;
  final String matchTitle;
  final String iconUrl;
  final String iconSvg;

  IconData _iconForTitle(String text) {
    final t = text.toLowerCase();
    if (t.contains('yonuvchan') || t.contains('portlovchi') || t.contains('легковоспламеняющиеся') || t.contains('взрывчатые')) {
      return Icons.local_fire_department;
    }
    if (t.contains('qurol') || t.contains('o\'q') || t.contains('oru') || t.contains('боеприпасы') || t.contains('пистолет')) {
      return Icons.report_problem;
    }
    if (t.contains('narkotik') || t.contains('dori') || t.contains('наркот') || t.contains('лекарств')) {
      return Icons.medication;
    }
    if (t.contains('zahar') || t.contains('kimyo') || t.contains('токсич') || t.contains('химич') || t.contains('яд')) {
      return Icons.science;
    }
    if (t.contains('akkumul') || t.contains('batareya') || t.contains('аккумул') || t.contains('батарейк')) {
      return Icons.battery_alert;
    }
    return Icons.block;
  }

  Widget _buildIcon() {
    const filter = ColorFilter.mode(_utsGreen, BlendMode.srcIn);
    final asset = prohibitedSvgAssetFor(matchTitle);
    if (asset != null) {
      return SvgPicture.asset(
        asset,
        width: 24,
        height: 24,
        colorFilter: filter,
        placeholderBuilder: (_) => Icon(
          _iconForTitle(title),
          color: _utsGreen,
          size: 24,
        ),
      );
    }
    final hasNetworkIcon = iconUrl.isNotEmpty && iconUrl.startsWith('http');
    if (hasNetworkIcon) {
      return Image.network(
        iconUrl,
        width: 24,
        height: 24,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => Icon(
          _iconForTitle(title),
          color: _utsGreen,
          size: 24,
        ),
      );
    }
    if (iconSvg.isNotEmpty) {
      final svgString =
          '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">$iconSvg</svg>';
      return SvgPicture.string(
        svgString,
        colorFilter: filter,
        width: 24,
        height: 24,
      );
    }
    return Icon(_iconForTitle(title), color: _utsGreen, size: 24);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE6ECE9)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: _utsGreen.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(8),
            child: _buildIcon(),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                height: 1.25,
                fontWeight: FontWeight.w600,
                color: _utsText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PartnershipScreen extends StatefulWidget {
  const PartnershipScreen({
    super.key,
    required this.api,
    required this.onChanged,
  });

  final ApiClient api;
  final Future<void> Function() onChanged;

  @override
  State<PartnershipScreen> createState() => _PartnershipScreenState();
}

class _PartnershipScreenState extends State<PartnershipScreen> {
  final _activity = TextEditingController();
  final _students = TextEditingController();
  final _experience = TextEditingController();
  final _phone = TextEditingController();
  var _loading = false;
  var _loadingProfile = true;
  UserProfile? _profile;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    setState(() => _loadingProfile = true);
    try {
      final data = await widget.api.get('/api/auth/me/');
      final profile = UserProfile.fromJson(_asMap(data));
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _loadingProfile = false;
      });
      final phone = profile.phone;
      if (_phone.text.isEmpty && phone != '-' && phone.isNotEmpty) {
        _phone.text = phone;
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingProfile = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  void dispose() {
    _activity.dispose();
    _students.dispose();
    _experience.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _loading = true);
    try {
      await widget.api.post(
        '/api/auth/partnership/',
        auth: true,
        body: {
          'activity': _activity.text.trim(),
          'students_count': int.tryParse(_students.text.trim()) ?? 0,
          'experience_years': int.tryParse(_experience.text.trim()) ?? 0,
          'phone': _phone.text.trim(),
        },
      );
      await widget.onChanged();
      await _loadProfile();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(tr('application_sent'))));
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingProfile) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('partner_title'))),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final profile = _profile;
    if (profile?.isCurator == true) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('partner_title'))),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _InfoCard(
              iconName: 'verified',
              title: tr('you_are_curator'),
              subtitle: tr('referral_subtitle'),
            ),
            if (profile!.referralLink.isNotEmpty) ...[
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  title: Text(tr('bot_link')),
                  subtitle: Text(profile.referralLink),
                  trailing: IconButton(
                    icon: const UtsIcon('copy', color: _utsGreen, size: 22),
                    onPressed: () => Clipboard.setData(
                      ClipboardData(text: profile.referralLink),
                    ),
                  ),
                ),
              ),
            ] else ...[
              const SizedBox(height: 12),
              _InfoCard(
                iconName: 'question',
                title: tr('bot_link_pending'),
                subtitle: tr('bot_link_pending_sub'),
              ),
            ],
          ],
        ),
      );
    }

    final app = profile?.partnershipApplication;
    if (app != null && app['status'] == 'pending') {
      return Scaffold(
        appBar: AppBar(title: Text(tr('partner_title'))),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _InfoCard(
              iconName: 'clock',
              title: tr('application_pending'),
              subtitle:
                  '${tr('activity_prefix')}: ${_text(app['activity'])}\n'
                  '${tr('students_label')}: ${_text(app['students_count'])}\n'
                  '${tr('experience_prefix')}: ${_text(app['experience_years'])} ${tr('years_unit')}',
            ),
          ],
        ),
      );
    }

    if (app != null && app['status'] == 'rejected') {
      return Scaffold(
        appBar: AppBar(title: Text(tr('partner_title'))),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _InfoCard(
              iconName: 'ban',
              title: tr('application_rejected'),
              subtitle: _text(app['admin_note']) == '-'
                  ? 'Quyidagi anketa orqali qayta yuborishingiz mumkin'
                  : _text(app['admin_note']),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _activity,
              decoration: InputDecoration(
                labelText: tr('activity_label'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _students,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: tr('students_count_q'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _experience,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: tr('experience_q'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: tr('phone_label')),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _loading ? null : _submit,
              child: Text(_loading ? tr('sending') : tr('resubmit')),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(tr('partner_title'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            tr('become_curator'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            tr('application_review_note'),
            style: const TextStyle(color: _utsMuted, height: 1.4),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _activity,
            decoration: InputDecoration(
              labelText: tr('activity_label'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _students,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: tr('students_count_q'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _experience,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: tr('experience_q'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: tr('phone_label')),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _loading ? null : _submit,
            child: Text(_loading ? tr('sending') : tr('send_btn')),
          ),
        ],
      ),
    );
  }
}

class CuratorPointsScreen extends StatelessWidget {
  const CuratorPointsScreen({super.key, required this.api});

  final ApiClient api;

  @override
  Widget build(BuildContext context) {
    return RefreshablePage(
      title: tr('points'),
      future: () => api.get('/api/auth/curator-stats/'),
      builder: (context, data) {
        final map = _asMap(data);
        final students = (map['students'] as List?) ?? [];
        return [
          _InfoCard(
            iconName: 'users',
            title: tr('students_label'),
            subtitle: '${map['students_count'] ?? 0} ${tr('students_count_unit')}',
          ),
          _InfoCard(
            iconName: 'warehouse',
            title: tr('cargo_weight_label'),
            subtitle: '${map['total_kg'] ?? 0} kg',
          ),
          _InfoCard(
            iconName: 'money',
            title: tr('total_amount'),
            subtitle: '\$${map['total_usd'] ?? 0}',
          ),
          const SizedBox(height: 12),
          Text(
            tr('added_students'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          if (students.isEmpty)
            EmptyState(text: tr('no_students_yet'))
          else
            ...students.map((item) {
              final s = Map<String, dynamic>.from(item as Map);
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: _utsGreen,
                    child: UtsIcon('profile', color: Colors.white, size: 20),
                  ),
                  title: Text(_text(s['full_name'])),
                  subtitle: Text('ID: ${_text(s['user_id'])}'),
                ),
              );
            }),
        ];
      },
    );
  }
}

class PointsInfoScreen extends StatelessWidget {
  const PointsInfoScreen({super.key, this.ballDisplay = 'U-0'});

  final String ballDisplay;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('points'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        children: [
          _InfoCard(iconName: 'star', title: tr('current_points'), subtitle: ballDisplay),
          const SizedBox(height: 12),
          BallTierProgressCard(balls: parseBallAmount(ballDisplay)),
        ],
      ),
    );
  }
}

class FlightsScreen extends StatelessWidget {
  const FlightsScreen({super.key, required this.api});

  final ApiClient api;

  static (Color bg, Color fg, Color border) _statusStyle(String raw, String display) {
    final code = raw.toLowerCase().replaceAll('’', "'").trim();
    final label = display.toLowerCase().replaceAll('’', "'").trim();

    bool hit(List<String> keys) =>
        keys.any((k) => code == k || code.contains(k) || label == k || label.contains(k));

    if (hit(['topshirildi', 'topshir', 'yetkazildi', 'delivered', 'kelgan', 'keldi'])) {
      return (const Color(0xFFE7F6E2), const Color(0xFF3D7C2C), const Color(0xFFB8DFAA));
    }
    if (hit(['bojxonada', 'bojxona', 'customs'])) {
      return (const Color(0xFFFEF3C7), const Color(0xFFA16207), const Color(0xFFFCD34D));
    }
    if (hit(['tranzitda', 'tranzit', 'transit'])) {
      return (const Color(0xFFEDE9FE), const Color(0xFF6D28D9), const Color(0xFFC4B5FD));
    }
    if (hit(['saralashda', 'saralash', 'sorting'])) {
      return (const Color(0xFFFFF7ED), const Color(0xFFC2410C), const Color(0xFFFED7AA));
    }
    if (hit(["yo'lda", 'yolda', 'onway', 'on_way'])) {
      return (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8), const Color(0xFF93C5FD));
    }
    // jarayonda / default
    return (const Color(0xFFE2E8F0), const Color(0xFF475569), const Color(0xFFCBD5E1));
  }

  @override
  Widget build(BuildContext context) {
    return RefreshablePage(
      title: tr('schedule_title'),
      future: () => api.get('/api/flights/', auth: false),
      builder: (context, data) {
        final items = _extractList(data);
        if (items.isEmpty) {
          return [EmptyState(text: tr('no_flights_yet'))];
        }
        return items.map((item) {
          final map = Map<String, dynamic>.from(item as Map);
          final name = _text(map['name']);
          final statusRaw = _text(map['status']);
          final status = _text(map['status_display'] ?? map['status']);
          final arrival = _text(map['arrival_date']);
          final style = _statusStyle(statusRaw, status);
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE6ECE9)),
            ),
            child: Row(
              children: [
                const UtsIconBadge(
                  name: 'flight',
                  size: 36,
                  iconSize: 18,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: _utsText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: style.$1,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: style.$3),
                        ),
                        child: Text(
                          status,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: style.$2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (arrival.isNotEmpty && arrival != '-')
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'Kelish sanasi',
                        style: TextStyle(
                          fontSize: 10,
                          color: _utsMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        arrival,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _utsGreen,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          );
        }).toList();
      },
    );
  }
}

String? _youtubeVideoId(String url) {
  final raw = url.trim();
  if (raw.isEmpty) return null;
  final patterns = [
    RegExp(r'youtu\.be\/([a-zA-Z0-9_-]{11})'),
    RegExp(r'[?&]v=([a-zA-Z0-9_-]{11})'),
    RegExp(r'embed\/([a-zA-Z0-9_-]{11})'),
    RegExp(r'shorts\/([a-zA-Z0-9_-]{11})'),
  ];
  for (final re in patterns) {
    final m = re.firstMatch(raw);
    if (m != null) return m.group(1);
  }
  return null;
}

class VideoTutorialsScreen extends StatelessWidget {
  const VideoTutorialsScreen({super.key, required this.api});

  final ApiClient api;

  @override
  Widget build(BuildContext context) {
    return RefreshablePage(
      title: tr('video_tutorials'),
      future: () => api.get('/api/services/videos/', auth: false),
      builder: (context, data) {
        final items = _extractList(data);
        if (items.isEmpty) {
          return [EmptyState(text: tr('no_videos_found'))];
        }
        return items.map((item) {
          final map = Map<String, dynamic>.from(item as Map);
          final title = _text(map['title']);
          final description = _text(map['description']);
          final url = _absoluteMediaUrl(map['video_url']?.toString());
          final kind = _text(map['kind']).toLowerCase();
          final ytId = _youtubeVideoId(url);
          final isYoutube = kind == 'youtube' || ytId != null;
          final isFile = kind == 'file' ||
              url.toLowerCase().contains('/static/mini_uploads/lessons/') ||
              RegExp(r'\.(mp4|webm|mov|m4v)(\?|$)', caseSensitive: false)
                  .hasMatch(url);

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE6ECE9)),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: url.isEmpty
                  ? null
                  : () async {
                      try {
                        if (isYoutube && ytId != null) {
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => _YoutubeLessonPlayer(
                                videoId: ytId,
                                title: title == '-' ? tr('video_tutorial_short') : title,
                              ),
                            ),
                          );
                        } else if (isFile) {
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => _FileLessonPlayer(
                                url: url,
                                title: title == '-' ? tr('video_tutorial_short') : title,
                              ),
                            ),
                          );
                        } else {
                          await openExternalUrl(url);
                        }
                      } catch (error) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                error.toString().isEmpty
                                    ? tr('video_open_error')
                                    : error.toString(),
                              ),
                            ),
                          );
                        }
                      }
                    },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 72,
                          height: 54,
                          decoration: BoxDecoration(
                            color: _utsGreen.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                            image: isYoutube && ytId != null
                                ? DecorationImage(
                                    image: NetworkImage(
                                      'https://img.youtube.com/vi/$ytId/hqdefault.jpg',
                                    ),
                                    fit: BoxFit.cover,
                                  )
                                : null,
                          ),
                          child: isYoutube && ytId != null
                              ? null
                              : const UtsIcon('video', color: _utsGreen, size: 26),
                        ),
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.play_arrow, color: Colors.white, size: 18),
                        ),
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title == '-' ? tr('video_tutorial_short') : title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: _utsText,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isYoutube
                                ? tr('video_youtube_label')
                                : (isFile ? tr('video_file_label') : url),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, color: _utsMuted),
                          ),
                          if (description != '-') ...[
                            const SizedBox(height: 4),
                            Text(
                              description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5, color: _utsMuted),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.chevron_right, color: _utsMuted),
                  ],
                ),
              ),
            ),
          );
        }).toList();
      },
    );
  }
}

class _YoutubeLessonPlayer extends StatefulWidget {
  const _YoutubeLessonPlayer({required this.videoId, required this.title});

  final String videoId;
  final String title;

  @override
  State<_YoutubeLessonPlayer> createState() => _YoutubeLessonPlayerState();
}

class _YoutubeLessonPlayerState extends State<_YoutubeLessonPlayer> {
  late final YoutubePlayerController _controller;

  @override
  void initState() {
    super.initState();
    _controller = YoutubePlayerController(
      initialVideoId: widget.videoId,
      flags: const YoutubePlayerFlags(
        autoPlay: true,
        mute: false,
        enableCaption: true,
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return YoutubePlayerBuilder(
      onExitFullScreen: () {
        SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      },
      player: YoutubePlayer(
        controller: _controller,
        showVideoProgressIndicator: true,
        progressIndicatorColor: _utsGreen,
      ),
      builder: (context, player) {
        return Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: Text(widget.title, style: const TextStyle(fontSize: 16)),
          ),
          body: Center(child: player),
        );
      },
    );
  }
}

class _FileLessonPlayer extends StatefulWidget {
  const _FileLessonPlayer({required this.url, required this.title});

  final String url;
  final String title;

  @override
  State<_FileLessonPlayer> createState() => _FileLessonPlayerState();
}

class _FileLessonPlayerState extends State<_FileLessonPlayer> {
  late final VideoPlayerController _controller;
  var _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() => _ready = true);
        _controller.play();
      }).catchError((Object e) {
        if (!mounted) return;
        setState(() => _error = e.toString());
      });
    _controller.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title, style: const TextStyle(fontSize: 16)),
      ),
      body: Center(
        child: _error != null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
              )
            : !_ready
                ? const CircularProgressIndicator(color: Colors.white)
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AspectRatio(
                        aspectRatio: _controller.value.aspectRatio == 0
                            ? 16 / 9
                            : _controller.value.aspectRatio,
                        child: VideoPlayer(_controller),
                      ),
                      const SizedBox(height: 12),
                      IconButton(
                        onPressed: () {
                          setState(() {
                            if (_controller.value.isPlaying) {
                              _controller.pause();
                            } else {
                              _controller.play();
                            }
                          });
                        },
                        icon: Icon(
                          _controller.value.isPlaying ? Icons.pause_circle : Icons.play_circle,
                          color: Colors.white,
                          size: 48,
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _WarehouseAddressCard extends StatelessWidget {
  const _WarehouseAddressCard({required this.title, required this.copyText});

  final String title;
  final String copyText;

  Future<void> _copy(BuildContext context) async {
    if (copyText.isEmpty || copyText == '-') return;
    await Clipboard.setData(ClipboardData(text: copyText));
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(tr('copied'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final lines = copyText
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 12, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: _utsText,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: tr('copy_tooltip'),
                  onPressed: () => _copy(context),
                  icon: const UtsIcon('copy', color: _utsGreen, size: 22),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  line,
                  style: const TextStyle(
                    fontSize: 16,
                    height: 1.45,
                    color: _utsText,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class WarehouseBottomSheet extends StatefulWidget {
  const WarehouseBottomSheet({super.key, required this.api, this.initialData});

  final ApiClient api;
  final dynamic initialData;

  @override
  State<WarehouseBottomSheet> createState() => _WarehouseBottomSheetState();
}

class _WarehouseBottomSheetState extends State<WarehouseBottomSheet> {
  late Future<dynamic> _future;

  @override
  void initState() {
    super.initState();
    _future = Future.value(widget.initialData ?? widget.api.get('/api/services/services-info/'));
  }

  Future<void> _refresh() async {
    setState(() {
      _future = widget.api.get('/api/services/services-info/');
    });
    await _future;
  }

  List<Widget> _buildCards(dynamic data) {
    final map = _asMap(data);
    final avia = _nestedMap(map, 'Xitoy_AVIA');
    final auto = _nestedMap(map, 'Xitoy_AVTO');
    final aviaCode = _text(avia['dispatch_code']);
    final avtoCode = _text(auto['dispatch_code']);

    if (aviaCode == '-' && avtoCode == '-') {
      return [
        EmptyState(
          text:
              tr('warehouse_id_missing'),
        ),
      ];
    }

    return [
      if (aviaCode != '-')
        _WarehouseAddressCard(
          title: 'AVIA ID',
          copyText: _text(avia['copy_text']),
        ),
      if (avtoCode != '-')
        _WarehouseAddressCard(
          title: 'AVTO ID',
          copyText: _text(auto['copy_text']),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.85;

    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: const BoxDecoration(
          color: _utsBackground,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 24,
              offset: Offset(0, -6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 48,
              height: 5,
              decoration: BoxDecoration(
                color: const Color(0xFFD1D5DB),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('warehouse_addresses_title'),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        color: _utsText,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const UtsIcon('close', color: _utsMuted, size: 22),
                  ),
                ],
              ),
            ),
            Flexible(
              child: FutureBuilder<dynamic>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError) {
                    return ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      children: [
                        EmptyState(text: snapshot.error.toString()),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _refresh,
                          child: Text(tr('retry')),
                        ),
                      ],
                    );
                  }
                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(
                      shrinkWrap: true,
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: ClampingScrollPhysics(),
                      ),
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                      children: _buildCards(snapshot.data),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ContactsScreen extends StatelessWidget {
  const ContactsScreen({super.key, required this.api});

  final ApiClient api;

  @override
  Widget build(BuildContext context) {
    return RefreshablePage(
      title: tr('contacts'),
      future: () => api.get('/api/services/services-info/', auth: false),
      builder: (context, data) {
        final contact = _nestedMap(_asMap(data), 'contact');
        final phone = _text(contact['phone']);
        final telegram = _text(contact['telegram']);
        final instagram = _text(contact['instagram']);
        return [
          _ActionInfoCard(
            iconName: 'contacts',
            title: tr('main_phone'),
            subtitle: phone,
            onTap: phone == '-' ? null : () => openPhone(phone),
          ),
          _ActionInfoCard(
            iconName: 'chat',
            title: 'Telegram',
            subtitle: telegram,
            onTap: telegram == '-'
                ? null
                : () => openExternalUrl(
                    telegram.startsWith('http')
                        ? telegram
                        : 'https://t.me/$telegram',
                  ),
          ),
          _ActionInfoCard(
            iconName: 'camera',
            title: 'Instagram',
            subtitle: instagram,
            onTap: instagram == '-'
                ? null
                : () => openExternalUrl(
                    instagram.startsWith('http')
                        ? instagram
                        : 'https://instagram.com/$instagram',
                  ),
          ),
        ];
      },
    );
  }
}

class PricesScreen extends StatelessWidget {
  const PricesScreen({super.key, required this.api});

  final ApiClient api;

  @override
  Widget build(BuildContext context) {
    return RefreshablePage(
      title: tr('prices'),
      future: () => api.get('/api/services/services-info/', auth: false),
      builder: (context, data) {
        final map = _asMap(data);
        final rate = _text(map['dollar_rate']);
        return [
          ..._priceCardsFromServices(data),
          if (rate != '-')
            _InfoCard(
              iconName: 'price',
              title: tr('dollar_rate'),
              subtitle: '$rate so\'m',
            ),
          const SizedBox(height: 8),
          Text(
            tr('prices_disclaimer'),
            style: const TextStyle(fontSize: 16, color: _utsMuted, height: 1.5),
          ),
        ];
      },
    );
  }
}

class AboutCompanyScreen extends StatelessWidget {
  const AboutCompanyScreen({super.key, required this.api});

  final ApiClient api;

  @override
  Widget build(BuildContext context) {
    return RefreshablePage(
      title: tr('about_company'),
      future: () => api.get('/api/services/services-info/', auth: false),
      builder: (context, data) {
        return [
          const _CompanyHeroCard(),
          const SizedBox(height: 8),
          const Text(
            'UTS Logistic — “SADIKO EXPRESS” MCHJ Xitoydan O‘zbekistonga yuklarni havo va avtomobil transporti orqali tez, xavfsiz va ishonchli yetkazib beruvchi logistika kompaniyasidir. Kompaniya mijozlarga qulay tariflar, sifatli xizmat va yuklarni o‘z vaqtida yetkazib berishni taklif etadi.',
            style: TextStyle(fontSize: 16, color: _utsText, height: 1.5),
          ),
        ];
      },
    );
  }
}

class _CompanyHeroCard extends StatelessWidget {
  const _CompanyHeroCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                UtsIcon('company', color: _utsGreen, size: 28),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'UTS Cargo',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w500,
                          color: _utsText,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'MCHJ SADIKO EXPRESS',
                        style: TextStyle(fontSize: 15, color: _utsMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  /// GitHub: https://github.com/RakhmatovSanjarbek/uts — notifications_page.dart
  static const _screenBg = Color(0xFFF8F9FA);
  static const _gray = Color(0xFF9E9E9E);

  late Future<dynamic> _future;
  List<Map<String, dynamic>> _items = [];
  var _markingAll = false;
  var _loaded = false;

  @override
  void initState() {
    super.initState();
    _future = _loadAndStore();
  }

  @override
  void dispose() {
    Future<void>(() async {
      try {
        await widget.api.post('/api/notifications/mark-read/', auth: true);
      } catch (_) {}
    });
    super.dispose();
  }

  Future<dynamic> _loadAndStore() async {
    final data = await widget.api.get('/api/notifications/');
    final list = _extractList(data)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    if (mounted) {
      setState(() {
        _items = list;
        _loaded = true;
      });
    }
    return data;
  }

  Future<void> _refresh() async {
    final next = _loadAndStore();
    setState(() {
      _future = next;
      _loaded = false;
    });
    await next;
  }

  Future<void> _markAllRead() async {
    if (_markingAll) return;
    _markingAll = true;
    try {
      await widget.api.post('/api/notifications/mark-read/', auth: true);
      if (!mounted) return;
      setState(() {
        for (final item in _items) {
          item['is_read'] = true;
        }
      });
    } catch (_) {
    } finally {
      _markingAll = false;
    }
  }

  int get _unreadCount => _items.where((m) => m['is_read'] != true).length;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<dynamic>(
      future: _future,
      builder: (context, snapshot) {
        final waiting =
            snapshot.connectionState == ConnectionState.waiting && !_loaded;

        // GitHub notifications_page.dart AppBar — global theme (fontSize 28) ni
        // ustiga yozib, faqat shu sahifa headerini yashil qilamiz.
        return Theme(
          data: Theme.of(context).copyWith(
            appBarTheme: const AppBarTheme(
              backgroundColor: _utsGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              scrolledUnderElevation: 0,
              centerTitle: false,
              surfaceTintColor: Colors.transparent,
              iconTheme: IconThemeData(color: Colors.white),
              actionsIconTheme: IconThemeData(color: Colors.white),
              titleTextStyle: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            ),
          ),
          child: Scaffold(
            backgroundColor: _screenBg,
            appBar: AppBar(
              backgroundColor: _utsGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              scrolledUnderElevation: 0,
              surfaceTintColor: Colors.transparent,
              centerTitle: false,
              systemOverlayStyle: const SystemUiOverlayStyle(
                statusBarColor: _utsGreen,
                statusBarIconBrightness: Brightness.light,
                statusBarBrightness: Brightness.dark,
              ),
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              title: Text(tr('notifications')),
              actions: [
                if (_unreadCount > 0)
                  TextButton(
                    onPressed: _markAllRead,
                    child: Text(
                      tr('mark_all_read'),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
              ],
            ),
            body: ScrollConfiguration(
              behavior: const _NoStretchScrollBehavior(),
              child: waiting
                  ? const Center(child: CircularProgressIndicator(color: _utsGreen))
                  : snapshot.hasError
                      ? _buildError(snapshot.error)
                      : _buildList(),
            ),
          ),
        );
      },
    );
  }

  Widget _buildError(Object? error) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 64, color: _gray),
          const SizedBox(height: 16),
          Text(
            tr('error_occurred'),
            style: const TextStyle(color: _gray, fontSize: 16),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _utsGreen),
            onPressed: _refresh,
            child: Text(tr('retry'), style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_items.isEmpty) {
      return RefreshIndicator(
        color: _utsGreen,
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: ClampingScrollPhysics(),
          ),
          children: [
            SizedBox(height: MediaQuery.of(context).size.height * 0.22),
            Icon(
              Icons.notifications_none_outlined,
              size: 80,
              color: _gray.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              tr('no_notifications'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _gray,
                fontSize: 18,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                tr('notifications_hint'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: _gray, fontSize: 14),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: _utsGreen,
      onRefresh: _refresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _items.length,
        itemBuilder: (context, index) {
          final map = _items[index];
          return _NotificationCard(
            item: map,
            onTap: () {
              if (map['is_read'] == true) return;
              setState(() => map['is_read'] = true);
            },
          );
        },
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  /// GitHub `notifications_page.dart` → `_NotificationItem` dizayni.
  /// Ikonka: fura emas — yashil qo'ng'iroqcha (UTS SVG).
  const _NotificationCard({required this.item, required this.onTap});

  final Map<String, dynamic> item;
  final VoidCallback onTap;

  static const _gray = Color(0xFF9E9E9E);

  bool get _isUnread => item['is_read'] != true;

  String get _title => _text(item['title']);

  String get _body {
    final body = _text(item['body']);
    if (body != '-' && body.isNotEmpty) return body;
    final sub = _text(item['subtitle']);
    if (sub != '-' && sub.isNotEmpty) return sub;
    return '';
  }

  String _relativeTime() {
    final raw = _text(item['created_at']);
    if (raw == '-' || raw.isEmpty) return '';
    DateTime? dt;
    try {
      dt = DateTime.tryParse(raw)?.toLocal();
    } catch (_) {}
    if (dt == null) return raw;
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return tr('just_now');
    if (diff.inMinutes < 60) return '${diff.inMinutes} ${tr('minutes_ago')}';
    if (diff.inHours < 24) return '${diff.inHours} ${tr('hours_ago')}';
    if (diff.inDays == 1) return tr('yesterday');
    if (diff.inDays < 7) return '${diff.inDays} ${tr('days_ago')}';
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final yy = dt.year.toString();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return '$dd.$mm.$yy $hh:$mi';
  }

  @override
  Widget build(BuildContext context) {
    final body = _body;
    final time = _relativeTime();

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        decoration: BoxDecoration(
          color: _isUnread
              ? _utsGreen.withValues(alpha: 0.05)
              : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _isUnread
                ? _utsGreen.withValues(alpha: 0.20)
                : Colors.transparent,
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _utsGreen.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const UtsIcon('bell', color: _utsGreen, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _title,
                            style: TextStyle(
                              fontWeight:
                                  _isUnread ? FontWeight.bold : FontWeight.w500,
                              fontSize: 15,
                              color: Colors.black,
                            ),
                          ),
                        ),
                        if (_isUnread)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: _utsGreen,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    if (body.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _gray,
                          fontSize: 13,
                        ),
                      ),
                    ],
                    if (time.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        time,
                        style: TextStyle(
                          color: _gray.withValues(alpha: 0.7),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  final _weightController = TextEditingController();
  final _lengthController = TextEditingController();
  final _widthController = TextEditingController();
  final _heightController = TextEditingController();
  final _commentController = TextEditingController();
  File? _image;
  var _loading = false;
  String? _message;

  @override
  void dispose() {
    _weightController.dispose();
    _lengthController.dispose();
    _widthController.dispose();
    _heightController.dispose();
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked != null) {
      setState(() => _image = File(picked.path));
    }
  }

  Future<void> _submit() async {
    if (_image == null) {
      setState(() => _message = 'Tovar rasmini tanlang');
      return;
    }
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      await widget.api.postMultipart(
        '/api/services/calculator/',
        fields: {
          'weight': _weightController.text,
          'length': _lengthController.text,
          'width': _widthController.text,
          'height': _heightController.text,
          if (_commentController.text.trim().isNotEmpty)
            'comment': _commentController.text.trim(),
        },
        files: {'image': _image!},
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('calc_request_sent')),
          ),
        );
        Navigator.of(context).pop();
      }
    } catch (error) {
      setState(() => _message = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('calc_title_goods'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          const Text(
            'Tovar rasmi va o\'lchamlarini kiriting. Admin narxni hisoblab beradi.',
            style: TextStyle(color: _utsMuted, fontSize: 15, height: 1.4),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _pickImage,
            icon: const UtsIcon('photo', color: _utsGreen, size: 20),
            label: Text(_image == null ? tr('choose_image') : tr('image_chosen')),
          ),
          if (_image != null) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.file(
                _image!,
                height: 180,
                width: double.infinity,
                fit: BoxFit.cover,
              ),
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _weightController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tr('weight_kg')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _lengthController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tr('length_cm')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _widthController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tr('width_cm')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _heightController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tr('height_cm')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _commentController,
            decoration: InputDecoration(labelText: tr('comment_optional')),
            maxLines: 3,
          ),
          if (_message != null) ...[
            const SizedBox(height: 12),
            Text(_message!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _loading ? null : _submit,
            child: _loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(tr('send_btn')),
          ),
        ],
      ),
    );
  }
}

class _ActionInfoCard extends StatelessWidget {
  const _ActionInfoCard({
    required this.iconName,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final String iconName;
  final String title;
  final String subtitle;
  final Future<void> Function()? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: onTap == null
            ? null
            : () async {
                try {
                  await onTap!();
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(error.toString())));
                  }
                }
              },
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          child: Row(
            children: [
              SizedBox(
                width: 46,
                child: UtsIconBadge(
                  name: iconName,
                  size: 40,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [_utsGreenSoft, _utsGreen],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w500,
                        color: _utsText,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 17, color: _utsMuted),
                    ),
                  ],
                ),
              ),
              if (onTap != null)
                const UtsIcon('chevron', color: _utsMuted, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class CardPaymentScreen extends StatefulWidget {
  const CardPaymentScreen({super.key, required this.item, required this.api});

  final Map<String, dynamic> item;
  final ApiClient api;

  @override
  State<CardPaymentScreen> createState() => _CardPaymentScreenState();
}

class _CardPaymentScreenState extends State<CardPaymentScreen> {
  bool _loading = false;
  bool _submitting = false;
  File? _receipt;
  Map<String, dynamic>? _config;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    setState(() => _loading = true);
    try {
      final data = await widget.api.get('/api/cargo/payment-config/', auth: true);
      if (mounted && data is Map) {
        setState(() => _config = Map<String, dynamic>.from(data));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${tr('card_load_error')}: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked != null && mounted) {
      setState(() => _receipt = File(picked.path));
    }
  }

  Future<void> _submit() async {
    if (_receipt == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('please_upload_receipt'))),
      );
      return;
    }

    final orderId = widget.item['id']?.toString() ?? '';
    if (orderId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('order_id_not_found'))),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      await widget.api.postMultipart(
        '/api/cargo/payment/',
        fields: {'order_id': orderId, 'payment_method': 'card'},
        files: {'receipt': _receipt!},
      );
      widget.item['payment_status'] = 'verification';
      widget.item['payment_method'] = 'card';
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('payment_receipt_sent')),
            backgroundColor: const Color(0xFF16A34A),
          ),
        );
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${tr('error_prefix')}: $error'), backgroundColor: const Color(0xFFE11D48)),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  double get _amountUzs {
    final rate = (_config?['exchange_rate'] ?? 12600) as num;
    final priceUsd = (widget.item['price_uzs'] ?? 0) > 0
        ? ((widget.item['price_uzs'] ?? 0) / rate)
        : (widget.item['price_usd'] ?? 0.0);
    final usd = (priceUsd is num ? priceUsd : 0.0) as double;
    return usd * rate;
  }

  String get _cardNumber => _text(_config?['card_number'] ?? '8600 0000 0000 0000');
  String get _cardHolder => _text(_config?['card_holder'] ?? 'Admin karta egasi');

  @override
  Widget build(BuildContext context) {
    final priceUsd = widget.item['price_usd'] ?? 0.0;
    final amountUzs = _amountUzs;

    return Scaffold(
      backgroundColor: _utsBackground,
      appBar: AppBar(
        backgroundColor: _utsBackground,
        elevation: 0,
        foregroundColor: _utsText,
        title: Text(
          tr('card_payment_title'),
          style: const TextStyle(color: _utsText, fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [_utsGreenSoft, _utsGreen],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: _utsGreen.withValues(alpha: 0.22),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                tr('transfer_to_card'),
                                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
                              ),
                              IconButton(
                                icon: const Icon(Icons.copy, color: Colors.white, size: 18),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: _cardNumber.replaceAll(' ', '')));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(tr('card_copied'))),
                                  );
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          Text(
                            _cardNumber,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 2,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _cardHolder,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE3ECEA)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'To\'lov summasi',
                            style: TextStyle(fontSize: 13, color: _utsMuted, fontWeight: FontWeight.w500),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '\$${priceUsd.toStringAsFixed(2)}',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _utsText),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${amountUzs.toStringAsFixed(0)} ${tr('som')}',
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _utsGreen),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${tr('rate_label')}: 1 USD = ${_config?['exchange_rate'] ?? 12600} ${tr('som')}',
                            style: const TextStyle(fontSize: 12, color: _utsMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    GestureDetector(
                      onTap: _pickImage,
                      child: Container(
                        width: double.infinity,
                        height: 180,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F7F6),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE3ECEA)),
                        ),
                        child: _receipt == null
                            ? Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.add_photo_alternate_outlined, color: _utsGreen, size: 46),
                                  const SizedBox(height: 10),
                                  Text(
                                    tr('upload_receipt_photo'),
                                    style: const TextStyle(color: _utsMuted, fontSize: 14, fontWeight: FontWeight.w500),
                                  ),
                                ],
                              )
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: Image.file(
                                  _receipt!,
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  height: double.infinity,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _utsGreen,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: _submitting ? null : _submit,
                        child: _submitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text(
                                'To\'lov qildim',
                                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

List<dynamic> _extractList(dynamic data) {
  if (data is List) return data;
  if (data is Map) {
    final items = data['items'];
    if (items is List) return items;
    final results = data['results'];
    if (results is List) return results;
    if (results is Map && results['results'] is List) {
      return results['results'] as List;
    }
  }
  return const [];
}

class PostDeliveryScreen extends StatefulWidget {
  const PostDeliveryScreen({super.key, required this.item, required this.api});

  final Map<String, dynamic> item;
  final ApiClient api;

  @override
  State<PostDeliveryScreen> createState() => _PostDeliveryScreenState();
}

class _PostDeliveryScreenState extends State<PostDeliveryScreen> {
  String? _selectedService;
  String? _selectedProvince;
  final _districtController = TextEditingController();
  final _addressController = TextEditingController();
  final _phoneController = TextEditingController();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final raw = _text(widget.item['phone']);
    _phoneController.text = raw.startsWith('+') ? raw : (raw == '-' || raw.isEmpty ? '+' : '+$raw');
  }

  final List<String> _provinces = [
    "Toshkent shahri",
    "Toshkent viloyati",
    "Andijon viloyati",
    "Buxoro viloyati",
    "Farg'ona viloyati",
    "Jizzax viloyati",
    "Xorazm viloyati",
    "Namangan viloyati",
    "Navoiy viloyati",
    "Qashqadaryo viloyati",
    "Samarqand viloyati",
    "Sirdaryo viloyati",
    "Surxondaryo viloyati",
    "Qoraqalpog'iston Respublikasi"
  ];

  Future<void> _submit() async {
    if (_selectedService == null ||
        _selectedProvince == null ||
        _districtController.text.trim().isEmpty ||
        _addressController.text.trim().isEmpty ||
        _phoneController.text.trim().isEmpty) {
      return;
    }

    setState(() => _submitting = true);
    final orderId = widget.item['id']?.toString() ?? '';
    try {
      await widget.api.postMultipart(
        '/api/cargo/delivery/',
        fields: {
          'order_id': orderId,
          'delivery_type': 'post',
          'post_service': _selectedService!,
          'province': _selectedProvince!,
          'district': _districtController.text.trim(),
          'address': _addressController.text.trim(),
          'phone': _phoneController.text.trim(),
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('post_delivery_accepted')),
            backgroundColor: const Color(0xFF16A34A),
          ),
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${tr('error_prefix')}: $e'),
            backgroundColor: const Color(0xFFE11D48),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      filled: true,
      fillColor: const Color(0xFFF3F7F6),
      hintText: hint,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      hintStyle: const TextStyle(color: _utsMuted, fontSize: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _utsGreen, width: 1.5),
      ),
    );
  }

  Widget _buildServiceRow(String label, String value) {
    final selected = _selectedService == value;
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedService = value;
        });
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? _utsGreen.withValues(alpha: 0.06) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? _utsGreen : const Color(0xFFE3ECEA),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selected ? _utsGreen : _utsMuted,
              size: 22,
            ),
            const SizedBox(width: 14),
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: selected ? _utsGreen : _utsText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _selectedService != null &&
        _selectedProvince != null &&
        _districtController.text.trim().isNotEmpty &&
        _addressController.text.trim().isNotEmpty &&
        _phoneController.text.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: _utsBackground,
      appBar: AppBar(
        backgroundColor: _utsBackground,
        elevation: 0,
        foregroundColor: _utsText,
        title: Text(
          tr('post_send_title'),
          style: const TextStyle(color: _utsText, fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('select_post_service'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: _utsText),
              ),
              const SizedBox(height: 12),
              _buildServiceRow('EMU', 'EMU'),
              _buildServiceRow('BTS', 'BTS'),
              _buildServiceRow(tr('uzpost_free'), 'UZPOST'),
              const SizedBox(height: 12),
              AnimatedSize(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
                child: _selectedService != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Divider(height: 24, color: Color(0xFFE3ECEA)),
                          Text(
                            tr('select_region_colon'),
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _utsText),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF3F7F6),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFE3ECEA)),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _selectedProvince,
                                isExpanded: true,
                                hint: Text(tr('select_region')),
                                dropdownColor: Colors.white,
                                items: _provinces.map((p) {
                                  return DropdownMenuItem(
                                    value: p,
                                    child: Text(p, style: const TextStyle(color: _utsText)),
                                  );
                                }).toList(),
                                onChanged: (val) {
                                  setState(() {
                                    _selectedProvince = val;
                                  });
                                },
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            tr('enter_district'),
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _utsText),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _districtController,
                            decoration: _inputDecoration(tr('district_name_hint')),
                            style: const TextStyle(color: _utsText),
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            tr('enter_home_address'),
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _utsText),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _addressController,
                            decoration: _inputDecoration(tr('street_hint')),
                            style: const TextStyle(color: _utsText),
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            tr('your_phone'),
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _utsText),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            decoration: _inputDecoration('+998 90 123 45 67'),
                            style: const TextStyle(color: _utsText),
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 20),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _utsGreen,
                  disabledBackgroundColor: const Color(0xFFE3ECEA),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
                onPressed: canSubmit && !_submitting ? _submit : null,
                child: _submitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : Text(
                        tr('leave_application'),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: canSubmit ? Colors.white : _utsMuted,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class YandexDeliveryScreen extends StatefulWidget {
  const YandexDeliveryScreen({super.key, required this.item, required this.api});

  final Map<String, dynamic> item;
  final ApiClient api;

  @override
  State<YandexDeliveryScreen> createState() => _YandexDeliveryScreenState();
}

class _YandexDeliveryScreenState extends State<YandexDeliveryScreen> {
  static const _defaultCenter = LatLng(41.311151, 69.279737);

  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _mapController = MapController();
  LatLng _center = _defaultCenter;
  bool _submitting = false;
  bool _locating = true;
  String _geoStatus = '';

  @override
  void initState() {
    super.initState();
    final raw = _text(widget.item['phone']);
    _phoneController.text = raw.startsWith('+') ? raw : (raw == '-' || raw.isEmpty ? '+' : '+$raw');
    // Uy manzili bo'sh — foydalanuvchi qo'lda kiritadi
    _geoStatus = tr('geo_locating');
    WidgetsBinding.instance.addPostFrameCallback((_) => _locateMe(userTriggered: false));
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _addressController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _locateMe({required bool userTriggered}) async {
    setState(() {
      _locating = true;
      _geoStatus = tr('geo_locating');
    });
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        setState(() {
          _locating = false;
          _geoStatus = tr('geo_failed');
        });
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          _locating = false;
          _geoStatus = tr('geo_failed');
        });
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      final point = LatLng(pos.latitude, pos.longitude);
      if (!mounted) return;
      setState(() {
        _center = point;
        _locating = false;
        _geoStatus = tr('geo_found');
      });
      _mapController.move(point, 17);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _geoStatus = tr('geo_failed');
      });
    }
  }

  Future<void> _submit() async {
    if (_phoneController.text.trim().isEmpty || _addressController.text.trim().isEmpty) {
      return;
    }

    setState(() => _submitting = true);
    final orderId = widget.item['id']?.toString() ?? '';
    try {
      await widget.api.postMultipart(
        '/api/cargo/delivery/',
        fields: {
          'order_id': orderId,
          'delivery_type': 'yandex',
          'phone': _phoneController.text.trim(),
          'address': _addressController.text.trim(),
          'latitude': _center.latitude.toString(),
          'longitude': _center.longitude.toString(),
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('yandex_delivery_accepted')),
            backgroundColor: const Color(0xFF16A34A),
          ),
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${tr('error_prefix')}: $e'),
            backgroundColor: const Color(0xFFE11D48),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      filled: true,
      fillColor: const Color(0xFFF3F7F6),
      hintText: hint,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      hintStyle: const TextStyle(color: _utsMuted, fontSize: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _utsGreen, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _phoneController.text.trim().isNotEmpty && _addressController.text.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: _utsBackground,
      appBar: AppBar(
        backgroundColor: _utsBackground,
        elevation: 0,
        foregroundColor: _utsText,
        title: Text(
          tr('yandex_send_short'),
          style: const TextStyle(color: _utsText, fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('locate_on_map'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: _utsText),
              ),
              const SizedBox(height: 4),
              Text(
                tr('map_drag_hint'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: _utsMuted),
              ),
              const SizedBox(height: 12),
              Container(
                height: 280,
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F7F6),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE3ECEA)),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: _center,
                        initialZoom: 16,
                        minZoom: 3,
                        maxZoom: 19,
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                        ),
                        onPositionChanged: (pos, hasGesture) {
                          _center = pos.center;
                        },
                        onMapEvent: (event) {
                          if (event is MapEventMoveEnd || event is MapEventFlingAnimationEnd) {
                            setState(() {});
                          }
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'uz.utsgroup.cargo',
                        ),
                      ],
                    ),
                    const IgnorePointer(
                      child: Center(
                        child: Padding(
                          padding: EdgeInsets.only(bottom: 36),
                          child: Icon(Icons.location_on, color: _utsGreen, size: 42),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        elevation: 3,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: _locating ? null : () => _locateMe(userTriggered: true),
                          child: SizedBox(
                            width: 42,
                            height: 42,
                            child: _locating
                                ? const Padding(
                                    padding: EdgeInsets.all(11),
                                    child: CircularProgressIndicator(strokeWidth: 2, color: _utsGreen),
                                  )
                                : const Icon(Icons.my_location, color: _utsGreen),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_geoStatus.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  _geoStatus,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _utsMuted),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                tr('enter_home_address'),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _utsText),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _addressController,
                decoration: _inputDecoration(tr('street_hint')),
                style: const TextStyle(color: _utsText),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              Text(
                tr('your_phone'),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _utsText),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: _inputDecoration('+998 90 123 45 67'),
                style: const TextStyle(color: _utsText),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _utsGreen,
                  disabledBackgroundColor: const Color(0xFFE3ECEA),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
                onPressed: canSubmit && !_submitting ? _submit : null,
                child: _submitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : Text(
                        tr('leave_application'),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: canSubmit ? Colors.white : _utsMuted,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
