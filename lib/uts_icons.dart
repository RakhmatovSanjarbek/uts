import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Material + GitHub UTS SVG icons (dizayn assetlari `assets/svg/`).
class UtsIcon extends StatelessWidget {
  const UtsIcon(
    this.name, {
    super.key,
    this.size = 24,
    this.color = Colors.white,
    this.strokeWidth = 1.7,
    this.active = false,
  });

  final String name;
  final double size;
  final Color color;
  final double strokeWidth;
  final bool active;

  static const _svgMap = <String, String>{
    'ban': 'assets/svg/ic_warning.svg',
    'calc': 'assets/svg/ic_calculator.svg',
    'flight': 'assets/svg/ic_plane.svg',
    'star': 'assets/svg/ic_star.svg',
    'video': 'assets/svg/ic_video.svg',
    'warehouse': 'assets/svg/order/ic_warehouse.svg',
    'price': 'assets/svg/ic_money.svg',
    'company': 'assets/svg/ic_company.svg',
    'contacts': 'assets/svg/ic_contact.svg',
    'bell': 'assets/svg/ic_notifications.svg',
    'pin': 'assets/svg/ic_location.svg',
    'home': 'assets/svg/ic_home.svg',
    'orders': 'assets/svg/ic_box.svg',
    'chat': 'assets/svg/ic_message.svg',
    'profile': 'assets/svg/ic_profile.svg',
    'passport': 'assets/svg/ic_id.svg',
    'badge': 'assets/svg/ic_badge.svg',
    'copy': 'assets/svg/ic_copy.svg',
    'settings': 'assets/svg/ic_settings.svg',
    'logout': 'assets/svg/ic_logout.svg',
    'send': 'assets/svg/ic_send.svg',
    'qr': 'assets/svg/ic_qr_code.svg',
    'money': 'assets/svg/ic_money.svg',
  };

  static const _svgActiveMap = <String, String>{
    'home': 'assets/svg/ic_active_home.svg',
    'orders': 'assets/svg/ic_active_box.svg',
    'chat': 'assets/svg/ic_active_message.svg',
    'profile': 'assets/svg/ic_active_profile.svg',
  };

  static IconData iconDataFor(String name) {
    switch (name) {
      case 'ban':
        return Icons.block;
      case 'calc':
        return Icons.calculate_outlined;
      case 'flight':
        return Icons.flight;
      case 'star':
        return Icons.star_outline;
      case 'video':
        return Icons.play_circle_outline;
      case 'warehouse':
        return Icons.warehouse_outlined;
      case 'price':
        return Icons.monetization_on;
      case 'learning':
        return Icons.school_outlined;
      case 'handshake':
        return Icons.handshake_outlined;
      case 'company':
        return Icons.business_outlined;
      case 'contacts':
        return Icons.phone_iphone;
      case 'bell':
        return Icons.notifications_outlined;
      case 'bell_off':
        return Icons.notifications_off_outlined;
      case 'pin':
        return Icons.location_on_outlined;
      case 'home':
        return Icons.home_rounded;
      case 'orders':
        return Icons.inventory_2_outlined;
      case 'chat':
        return Icons.chat_bubble_outline;
      case 'profile':
        return Icons.person_outline;
      case 'verified':
        return Icons.verified_outlined;
      case 'truck':
        return Icons.local_shipping_outlined;
      case 'shield':
        return Icons.shield_outlined;
      case 'settings':
        return Icons.settings_outlined;
      case 'users':
        return Icons.people_outline;
      case 'chart':
        return Icons.show_chart;
      case 'card':
        return Icons.credit_card_outlined;
      case 'receipt':
        return Icons.receipt_long_outlined;
      case 'mail':
        return Icons.mail_outline;
      case 'curator':
        return Icons.support_agent_outlined;
      case 'app':
        return Icons.smartphone;
      case 'lock':
        return Icons.lock_outline;
      case 'admin':
        return Icons.admin_panel_settings_outlined;
      case 'inbox':
        return Icons.inbox_outlined;
      case 'money':
        return Icons.payments_outlined;
      case 'question':
        return Icons.help_outline;
      case 'review':
        return Icons.rate_review_outlined;
      case 'link':
        return Icons.link;
      case 'clock':
        return Icons.access_time;
      case 'camera':
        return Icons.camera_alt_outlined;
      case 'send':
        return Icons.send;
      case 'login':
        return Icons.login;
      case 'passport':
        return Icons.badge_outlined;
      case 'logout':
        return Icons.logout;
      case 'chevron':
        return Icons.chevron_right;
      case 'copy':
        return Icons.copy;
      case 'close':
        return Icons.close;
      case 'external':
        return Icons.open_in_new;
      case 'qr':
        return Icons.qr_code;
      case 'sms':
        return Icons.sms_outlined;
      case 'badge':
        return Icons.badge_outlined;
      case 'photo':
        return Icons.photo_outlined;
      case 'edit':
        return Icons.edit;
      case 'calendar':
        return Icons.calendar_month_outlined;
      case 'store':
        return Icons.storefront_outlined;
      case 'scale':
        return Icons.monitor_weight_outlined;
      default:
        return Icons.circle_outlined;
    }
  }

  String? get _svgAsset {
    if (active && _svgActiveMap.containsKey(name)) {
      return _svgActiveMap[name];
    }
    return _svgMap[name];
  }

  @override
  Widget build(BuildContext context) {
    if (name == 'telegram_logo') {
      return Image.network(
        'https://upload.wikimedia.org/wikipedia/commons/thumb/8/82/Telegram_logo.svg/120px-Telegram_logo.svg.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
      );
    }
    if (name == 'instagram_logo') {
      return Image.network(
        'https://upload.wikimedia.org/wikipedia/commons/thumb/e/e7/Instagram_logo_2016.svg/120px-Instagram_logo_2016.svg.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
      );
    }

    final asset = _svgAsset;
    if (asset != null) {
      return SvgPicture.asset(
        asset,
        width: size,
        height: size,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      );
    }
    return Icon(iconDataFor(name), size: size, color: color);
  }
}

class UtsIconBadge extends StatelessWidget {
  const UtsIconBadge({
    super.key,
    required this.name,
    this.size = 42,
    this.iconSize,
    this.radius,
    this.gradient,
    this.backgroundColor,
    this.color,
  });

  final String name;
  final double size;
  final double? iconSize;
  final double? radius;
  final Gradient? gradient;
  final Color? backgroundColor;
  /// Solid badge fill when gradient is null (legacy API).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final glyph = iconSize ?? (size * 0.55);
    final r = radius ?? (size * 0.32);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: gradient,
        color: gradient == null
            ? (color ?? backgroundColor ?? const Color(0xFF0A5C45))
            : null,
        borderRadius: BorderRadius.circular(r),
      ),
      alignment: Alignment.center,
      child: UtsIcon(name, size: glyph, color: Colors.white),
    );
  }
}

/// GitHub `assets/svg/prohibited/*.svg` — title bo'yicha asset yo'li.
String? prohibitedSvgAssetFor(String title) {
  final t = title.toLowerCase();
  // Aniqroq matchlar oldin (takror / maxsus).
  if (t.contains('takror') || t.contains('повтор')) {
    return 'assets/svg/prohibited/time.svg';
  }
  const rules = <(List<String>, String)>[
    (['kley', 'yopishtir', 'клей'], 'concoction.svg'),
    (['dori', 'лекарств'], 'medicine.svg'),
    (['tibbiy', 'медицин', 'stethoscope'], 'stethoscope.svg'),
    (['spirt', 'alkogol', 'алкогол'], 'alcoholic.svg'),
    (['parfyum', 'парфюм'], 'perfume.svg'),
    (['tamaki', 'sigaret', 'табак', 'никот'], 'smoking.svg'),
    (['oksid', 'окисл'], 'science.svg'),
    (['qurol', 'оруж', 'пистолет'], 'gun.svg'),
    (['gaz', 'газ'], 'co2.svg'),
    (['giyohvand', 'narkotik', 'наркот'], 'drugs.svg'),
    (['oltin', 'tilla', 'золот'], 'gold.svg'),
    (['kumush', 'сереб'], 'gem.svg'),
    (['harbiy', 'воен'], 'military.svg'),
    (['sirena', 'сирен'], 'siren.svg'),
    (['termometr', 'термометр', 'simob', 'mercury'], 'mercury.svg'),
    (['batarey', 'akkumul', 'батарей', 'аккум'], 'batteries.svg'),
    (['ratsiya', 'раци'], 'walkie.svg'),
    (['linza', 'линз'], 'bionic.svg'),
    (['yog', "yog'", 'масло', 'масл'], 'oil.svg'),
    (['oziq', 'ovqat', 'еда', 'продукт'], 'food.svg'),
    (['urug', 'seed', 'семен'], 'seeds.svg'),
    (['meva', 'фрукт'], 'fruits.svg'),
    (['radioaktiv', 'радиоакт'], 'nuclear.svg'),
    (['gul', 'цвет'], 'flowers.svg'),
    (['portlov', 'взрыв'], 'grenade.svg'),
    (['lazer', 'лазер'], 'laser.svg'),
    (['zajigalka', 'зажигал'], 'lighter.svg'),
    (['pichoq', 'нож'], 'knife.svg'),
  ];
  for (final rule in rules) {
    if (rule.$1.any(t.contains)) {
      return 'assets/svg/prohibited/${rule.$2}';
    }
  }
  return null;
}
