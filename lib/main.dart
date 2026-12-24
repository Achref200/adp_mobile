import 'package:adp_mobile/app/app.dart';
import 'package:adp_mobile/app/router.dart';
import 'package:adp_mobile/core/design/appearance.dart';
import 'package:adp_mobile/core/storage/cache.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await initializeDateFormatting('fr_FR');
  Intl.defaultLocale = 'fr_FR';
  welcomeSeen = await Cache.read('welcome_seen') == true;
  await Appearance.load();
  runApp(const AdpApp());
}
