lib/main.dart
    import 'package:flutter/material.dart';
    import 'package:supabase_flutter/supabase_flutter.dart';

    Future<void> main() async {
    await Supabase.initialize(
        url: 'https://hzsnfzunuhiprcysxdmo.supabase.co',
        publishableKey: 'sb_publishable_7I6p9I6MCtDlAX-8ymdtNQ_NVVvAUCJ',
    );
    runApp(MyApp());
    }

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  await Supabase.initialize(
    url: 'https://hzsnfzunuhiprcysxdmo.supabase.co',
    publishableKey: 'sb_publishable_7I6p9I6MCtDlAX-8ymdtNQ_NVVvAUCJ',
  );
  runApp(MyApp());
}