import 'package:material_ui/material_ui.dart';
import '../../models/astrologer.dart';
import '../../services/api/user_api_service.dart';
import 'astrologers_chat.dart';

/// Call tab list (customer home): the shared ExpertListScreen in call mode.
class AstrologersCallScreen extends StatelessWidget {
  final UserApiService userApiService;
  final ValueChanged<Astrologer> onAstrologerTap;
  final ValueChanged<Astrologer> onStartCall;
  const AstrologersCallScreen({super.key, required this.userApiService, required this.onAstrologerTap, required this.onStartCall});

  @override
  Widget build(BuildContext context) =>
      ExpertListScreen(chat: false, userApiService: userApiService, onAstrologerTap: onAstrologerTap, onStart: onStartCall);
}
