import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:web/web.dart' as web;

void configureAppUrlStrategy() {
  usePathUrlStrategy();
}

void setWebDocumentTitle(String title) {
  if (title.trim().isNotEmpty) {
    web.document.title = title.trim();
  }
}
