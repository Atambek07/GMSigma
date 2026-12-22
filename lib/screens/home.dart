import 'package:material_ui/material_ui.dart';

import '../store.dart';
import '../ui.dart';
import 'play.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Store.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('GMSigma'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(child: Text('Серия: ${store.streak} дн.', style: const TextStyle(color: Palette.dim))),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FilledButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PlaySetupScreen())),
              child: const Text('Играть', style: TextStyle(fontSize: 20)),
            ),
          ],
        ),
      ),
    );
  }
}
