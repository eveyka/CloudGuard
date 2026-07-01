import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

class IconHelper {
  // ── Complete icon map (service icons + every category icon) ──────────────
  static final Map<String, dynamic> serviceIcons = {
    // ── Brand / service icons (FontAwesome) ──
    'google': FontAwesomeIcons.google,
    'gmail': Icons.email_rounded,
    'facebook': FontAwesomeIcons.facebook,
    'instagram': FontAwesomeIcons.instagram,
    'twitter': FontAwesomeIcons.twitter,
    'x': FontAwesomeIcons.xTwitter,
    'netflix': FontAwesomeIcons.play,
    'spotify': FontAwesomeIcons.spotify,
    'linkedin': FontAwesomeIcons.linkedin,
    'microsoft': FontAwesomeIcons.microsoft,
    'outlook': Icons.mail_rounded,
    'github': FontAwesomeIcons.github,
    'discord': FontAwesomeIcons.discord,
    'amazon': FontAwesomeIcons.amazon,
    'apple': FontAwesomeIcons.apple,
    'paypal': FontAwesomeIcons.paypal,
    'steam': FontAwesomeIcons.steam,
    'reddit': FontAwesomeIcons.reddit,
    'twitch': FontAwesomeIcons.twitch,
    'snapchat': FontAwesomeIcons.snapchat,
    'whatsapp': FontAwesomeIcons.whatsapp,
    'telegram': FontAwesomeIcons.telegram,
    'pinterest': FontAwesomeIcons.pinterest,
    'tiktok': FontAwesomeIcons.tiktok,
    'adobe': Icons.edit_rounded,
    'zoom': Icons.video_call_rounded,
    'slack': FontAwesomeIcons.slack,
    'dropbox': FontAwesomeIcons.dropbox,
    'email': Icons.email_rounded,
    'mail': Icons.mail_rounded,
    'bank': Icons.account_balance_rounded,
    'finance': Icons.payments_rounded,
    'game': Icons.sports_esports_rounded,
    'shopping': Icons.shopping_bag_rounded,
    'cloud_rounded': Icons.cloud_rounded,
    'social': Icons.people_rounded,
    'work': Icons.work_rounded,
    'personal': Icons.person_rounded,
    'vpn': Icons.vpn_lock_rounded,

    // ── Built-in category icons (used by default categories) ──
    'star': Icons.star_rounded,
    'image': Icons.image_rounded,
    'description': Icons.description_rounded,
    'folder_special': Icons.folder_special_rounded,
    'music_note': Icons.music_note_rounded,
    'videocam': Icons.videocam_rounded,
    'videocam_rounded': Icons.videocam_rounded,
    'lock': Icons.lock_rounded,
    'contacts': Icons.contacts_rounded,
    'credit_card': Icons.credit_card_rounded,

    // ── All icons available in AddCategorySheet ──
    // Folders & Files
    'folder': Icons.folder,
    'folder_open': Icons.folder_open,
    'snippet_folder': Icons.snippet_folder,
    'create_new_folder': Icons.create_new_folder,
    'topic': Icons.topic,
    'file_copy': Icons.file_copy,
    'assignment': Icons.assignment,
    'note': Icons.note,
    'source': Icons.source,
    'article': Icons.article,
    'book': Icons.book,
    'library_books': Icons.library_books,
    'collections_bookmark': Icons.collections_bookmark,
    'pages': Icons.pages,
    'menu_book': Icons.menu_book,
    // Images & Media
    'photo': Icons.photo,
    'photo_album': Icons.photo_album,
    'camera_alt': Icons.camera_alt,
    'collections': Icons.collections,
    'panorama': Icons.panorama,
    'landscape': Icons.landscape,
    'portrait': Icons.portrait,
    'filter_hdr': Icons.filter_hdr,
    'wb_sunny': Icons.wb_sunny,
    'bedtime': Icons.bedtime,
    'nature_people': Icons.nature_people,
    'movie': Icons.movie,
    'video_library': Icons.video_library,
    'play_circle': Icons.play_circle,
    // Business & Work
    'business_center': Icons.business_center,
    'cases': Icons.cases,
    'archive': Icons.archive,
    'inventory': Icons.inventory,
    'unarchive': Icons.unarchive,
    'inbox': Icons.inbox,
    'all_inbox': Icons.all_inbox,
    'analytics': Icons.analytics,
    'pie_chart': Icons.pie_chart,
    'bar_chart': Icons.bar_chart,
    'show_chart': Icons.show_chart,
    'attach_money': Icons.attach_money,
    'receipt': Icons.receipt,
    'calculate': Icons.calculate,
    'table_chart': Icons.table_chart,
    // Personal & Lifestyle
    'person': Icons.person,
    'people': Icons.people,
    'family_restroom': Icons.family_restroom,
    'pets': Icons.pets,
    'home': Icons.home,
    'cottage': Icons.cottage,
    'apartment': Icons.apartment,
    'kitchen': Icons.kitchen,
    'shopping_cart': Icons.shopping_cart,
    'shopping_bag': Icons.shopping_bag,
    'local_mall': Icons.local_mall,
    'card_giftcard': Icons.card_giftcard,
    'flight': Icons.flight,
    'luggage': Icons.luggage,
    'directions_car': Icons.directions_car,
    'map': Icons.map,
    // Tech & Device
    'computer': Icons.computer,
    'laptop': Icons.laptop,
    'smartphone': Icons.smartphone,
    'tablet': Icons.tablet,
    'memory': Icons.memory,
    'sd_storage': Icons.sd_storage,
    'cloud': Icons.cloud,
    'cloud_circle': Icons.cloud_circle,
    'wifi': Icons.wifi,
    'router': Icons.router,
    'settings': Icons.settings,
    'build': Icons.build,
    // Security & Misc
    'lock_open': Icons.lock_open,
    'vpn_key': Icons.vpn_key,
    'security': Icons.security,
    'shield': Icons.shield,
    'verified_user': Icons.verified_user,
    'privacy_tip': Icons.privacy_tip,
    'fingerprint': Icons.fingerprint,
    'favorite': Icons.favorite,
    'bookmark': Icons.bookmark,
    'label': Icons.label,
    'flag': Icons.flag,
    'assistant_photo': Icons.assistant_photo,
    'push_pin': Icons.push_pin,
    'campaign': Icons.campaign,
    // Education & Science
    'school': Icons.school,
    'auto_stories': Icons.auto_stories,
    'history_edu': Icons.history_edu,
    'science': Icons.science,
    'biotech': Icons.biotech,
    'functions': Icons.functions,
    'rule': Icons.rule,
    // Medical
    'medical_services': Icons.medical_services,
    'healing': Icons.healing,
    'local_hospital': Icons.local_hospital,
    'medication': Icons.medication,
    // Emoticons & Shapes
    'emoji_emotions': Icons.emoji_emotions,
    'emoji_events': Icons.emoji_events,
    'emoji_objects': Icons.emoji_objects,
    'emoji_flags': Icons.emoji_flags,
    'circle': Icons.circle,
    'square': Icons.square,
    'change_history': Icons.change_history,
    'category': Icons.category,
    // Additional generic
    'grid_view': Icons.grid_view,
    'list': Icons.list,
    'view_quilt': Icons.view_quilt,
    'dashboard': Icons.dashboard,
    'bolt': Icons.bolt,
    'local_fire_department': Icons.local_fire_department,
    'water_drop': Icons.water_drop,
    'grass': Icons.grass,
  };

  // ── Reverse map: IconData → name string ──────────────────────────────────
  static final Map<IconData, String> _reverseMap = {
    for (final e in serviceIcons.entries)
      if (e.value is IconData) (e.value as IconData): e.key,
  };

  static IconData getCategoryIcon(String? iconName) {
    if (iconName == null) return Icons.folder_open_rounded;
    return serviceIcons[iconName.toLowerCase()] ?? Icons.folder_open_rounded;
  }

  static String getIconName(IconData icon) {
    // Check direct reverse map first
    final name = _reverseMap[icon];
    if (name != null) return name;
    
    // Fallback: map common non-rounded icons in the category selector sheet to their database string names
    if (icon == Icons.image) return 'image';
    if (icon == Icons.description) return 'description';
    if (icon == Icons.music_note) return 'music_note';
    if (icon == Icons.lock) return 'lock';
    if (icon == Icons.contacts) return 'contacts';
    if (icon == Icons.star) return 'star';
    if (icon == Icons.folder) return 'folder';
    if (icon == Icons.videocam) return 'videocam';
    
    return 'folder';
  }

  static dynamic getIconData(String iconName) {
    return serviceIcons[iconName.toLowerCase()] ?? Icons.vpn_key_rounded;
  }

  static Widget buildIcon(String iconName, {Color? color, double? size}) {
    final iconData = getIconData(iconName);
    if (iconData is FaIconData) {
      return FaIcon(iconData, color: color, size: size);
    } else if (iconData is IconData) {
      return Icon(iconData, color: color, size: size);
    }
    return Icon(Icons.vpn_key_rounded, color: color, size: size);
  }

  static String detectIcon(String serviceName) {
    final name = serviceName.toLowerCase();

    if (name.contains('google') || name.contains('gmail')) return 'google';
    if (name.contains('facebook')) return 'facebook';
    if (name.contains('instagram')) return 'instagram';
    if (name.contains('twitter')) return 'twitter';
    if (name.contains('x.com')) return 'x';
    if (name.contains('netflix')) return 'netflix';
    if (name.contains('spotify')) return 'spotify';
    if (name.contains('linkedin')) return 'linkedin';
    if (name.contains('microsoft') || name.contains('outlook')) {
      return 'microsoft';
    }
    if (name.contains('github')) return 'github';
    if (name.contains('discord')) return 'discord';
    if (name.contains('amazon')) return 'amazon';
    if (name.contains('apple')) return 'apple';
    if (name.contains('paypal')) return 'paypal';
    if (name.contains('steam')) return 'steam';
    if (name.contains('reddit')) return 'reddit';
    if (name.contains('twitch')) return 'twitch';
    if (name.contains('snapchat')) return 'snapchat';
    if (name.contains('whatsapp')) return 'whatsapp';
    if (name.contains('telegram')) return 'telegram';
    if (name.contains('pinterest')) return 'pinterest';
    if (name.contains('tiktok')) return 'tiktok';
    if (name.contains('email') || name.contains('mail')) return 'email';
    if (name.contains('bank')) return 'bank';

    return '';
  }
}
