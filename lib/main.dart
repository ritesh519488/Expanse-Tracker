import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

// Firebase Console > Project settings se ye 5 values yahan daalein
const options = FirebaseOptions(
  apiKey: 'API_KEY',
  appId: 'APP_ID',
  messagingSenderId: 'SENDER_ID',
  projectId: 'PROJECT_ID',
  databaseURL: 'DATABASE_URL',
);

const cats = ['Khana', 'Travel', 'Ghar', 'Bills', 'Shopping', 'Sehat', 'Anya'];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: options);
  runApp(MaterialApp(
    title: 'Kharcha Khata',
    theme: ThemeData(colorSchemeSeed: Colors.teal),
    home: StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (_, s) => s.data == null ? const Login() : Home(uid: s.data!.uid),
    ),
  ));
}

void toast(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final email = TextEditingController(), pass = TextEditingController();

  Future<void> go(bool signUp) async {
    final auth = FirebaseAuth.instance;
    try {
      final e = email.text.trim();
      signUp
          ? await auth.createUserWithEmailAndPassword(email: e, password: pass.text)
          : await auth.signInWithEmailAndPassword(email: e, password: pass.text);
    } on FirebaseAuthException catch (x) {
      if (mounted) toast(context, x.message ?? 'Login nahi hua');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Kharcha Khata')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email')),
          TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Password (kam se kam 6)')),
          const SizedBox(height: 20),
          FilledButton(onPressed: () => go(false), child: const Text('Login karein')),
          TextButton(onPressed: () => go(true), child: const Text('Naya account banayein')),
        ]),
      );
}

class Home extends StatefulWidget {
  const Home({super.key, required this.uid});
  final String uid;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late final ref = FirebaseDatabase.instance.ref('users/${widget.uid}/expenses');
  late final stream = ref.onValue;
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);

  Future<void> edit([String? id, Map? old]) async {
    final title = TextEditingController(text: old?['title'] ?? '');
    final amount = TextEditingController(text: old?['amount']?.toString() ?? '');
    var cat = (old?['cat'] ?? cats.first) as String;
    var date = DateTime.tryParse(old?['date'] ?? '') ?? DateTime.now();
    await showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(id == null ? 'Kharcha jodein' : 'Kharcha badlein'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Rakam (₹)')),
              TextField(controller: title, decoration: const InputDecoration(labelText: 'Vivaran')),
              DropdownButton<String>(
                value: cat,
                isExpanded: true,
                items: [for (final x in cats) DropdownMenuItem(value: x, child: Text(x))],
                onChanged: (v) => set(() => cat = v!),
              ),
              TextButton(
                onPressed: () async {
                  final d = await showDatePicker(context: c, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100));
                  if (d != null) set(() => date = d);
                },
                child: Text('Tareekh: ${date.toIso8601String().substring(0, 10)}'),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                final a = double.tryParse(amount.text.trim());
                if (a == null || !a.isFinite || a <= 0 || title.text.trim().isEmpty) return;
                (id == null ? ref.push() : ref.child(id)).set({
                  'amount': a,
                  'title': title.text.trim(),
                  'cat': cat,
                  'date': date.toIso8601String().substring(0, 10),
                }).catchError((_) {
                  if (mounted) toast(context, 'Save nahi hua');
                });
                Navigator.pop(c);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  void shift(int n) => setState(() => month = DateTime(month.year, month.month + n));

  @override
  Widget build(BuildContext context) {
    final key = month.toIso8601String().substring(0, 7);
    return Scaffold(
      appBar: AppBar(title: const Text('Kharcha Khata'), actions: [
        IconButton(tooltip: 'Logout', icon: const Icon(Icons.logout), onPressed: () => FirebaseAuth.instance.signOut()),
      ]),
      floatingActionButton: FloatingActionButton(onPressed: () => edit(), child: const Icon(Icons.add)),
      body: StreamBuilder<DatabaseEvent>(
        stream: stream,
        builder: (context, s) {
          if (s.hasError) return const Center(child: Text('Data load nahi hua. Database rules check karein.'));
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final all = (s.data!.snapshot.value as Map?) ?? {};
          final rows = all.entries.where((e) => '${e.value['date']}'.startsWith(key)).toList()
            ..sort((a, b) => '${b.value['date']}'.compareTo('${a.value['date']}'));
          final total = rows.fold<double>(0, (t, e) => t + (e.value['amount'] as num));
          return Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(onPressed: () => shift(-1), icon: const Icon(Icons.chevron_left)),
              Text(key),
              IconButton(onPressed: () => shift(1), icon: const Icon(Icons.chevron_right)),
            ]),
            Text('₹${total.toStringAsFixed(2)}', style: Theme.of(context).textTheme.displaySmall),
            const Text('Swipe karke hatayein, tap karke badlein'),
            Expanded(
              child: ListView(children: [
                for (final e in rows)
                  Dismissible(
                    key: ValueKey(e.key),
                    background: Container(color: Colors.red),
                    confirmDismiss: (_) => showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(title: const Text('Hatana pakka hai?'), actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Nahi')),
                        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Haan')),
                      ]),
                    ),
                    onDismissed: (_) => ref.child('${e.key}').remove(),
                    child: ListTile(
                      title: Text('${e.value['title']}'),
                      subtitle: Text('${e.value['cat']}, ${e.value['date']}'),
                      trailing: Text('₹${e.value['amount']}'),
                      onTap: () => edit('${e.key}', e.value as Map),
                    ),
                  ),
              ]),
            ),
          ]);
        },
      ),
    );
  }
}
