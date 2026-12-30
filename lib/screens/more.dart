import 'package:cupertino_ui/cupertino_ui.dart';

import '../session.dart';
import '../widgets.dart';
import 'bot.dart';
import 'collect.dart';
import 'credentials.dart';
import 'notifications.dart';
import 'sources.dart';

class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    Widget link(IconData icon, String label, Widget page) => RowTile(
      onTap: () => push<void>(context, page),
      child: Row(
        children: [
          ExcludeSemantics(child: Icon(icon, size: 22, color: context.accentColor)),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: context.body)),
        ],
      ),
    );
    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      child: CustomScrollView(
        slivers: [
          const CupertinoSliverNavigationBar(largeTitle: Text('More')),
          SliverSafeArea(
            top: false,
            sliver: SliverList.list(
              children: [
                Group(
                  children: [
                    link(CupertinoIcons.checkmark_square, 'Daily collection', const CollectPage()),
                    link(CupertinoIcons.sunrise, 'Morning bot', const BotPage()),
                    link(CupertinoIcons.globe, 'Tender sources', const SourcesPage()),
                    link(CupertinoIcons.checkmark_seal, 'Company credentials', const CredentialsPage()),
                    link(CupertinoIcons.bell, 'Notifications', const NotificationsPage()),
                  ],
                ),
                Group(
                  title: 'Account',
                  footer: 'Excel imports, keywords, feed set-up and the Google API key are managed on the computer.',
                  children: [
                    Fact('Name', session.name),
                    Fact('Email', session.userEmail),
                    Fact('Roles', session.roles.map(_role).join(', ')),
                    Fact('Server', session.server),
                    ActionRow(
                      'Sign out',
                      destructive: true,
                      onPressed: () async {
                        if (await confirm(context, title: 'Sign out?', action: 'Sign out', destructive: true)) await session.signOut();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 28),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _role(String role) => switch (role) {
    'ADMIN' => 'Administrator',
    'BID_MANAGER' => 'Bid Manager',
    'BID_EXECUTIVE' => 'Bid Executive',
    'CREDENTIAL_VERIFIER' => 'Credential Verifier',
    _ => 'Viewer',
  };
}
