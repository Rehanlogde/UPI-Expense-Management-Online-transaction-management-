import 'package:flutter/material.dart';
import 'package:flutter_sms_inbox/flutter_sms_inbox.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
        primaryColor: Colors.greenAccent,
        colorScheme: const ColorScheme.dark(
          primary: Colors.greenAccent,
        ),
      ),
      home: const SmsInboxPage(),
    );
  }
}

class SmsInboxPage extends StatefulWidget {
  const SmsInboxPage({super.key});

  @override
  State<SmsInboxPage> createState() => _SmsInboxPageState();
}

class _SmsInboxPageState extends State<SmsInboxPage> {
  final SmsQuery _query = SmsQuery();

  List<SmsMessage> _messages = [];
  bool _loading = false;

  DateTime? _selectedDate;

  double _totalCredit = 0.0;
  double _totalDebit = 0.0;
  double? _currentBalance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pickDateAndLoadMessages();
    });
  }

  Future<void> _pickDateAndLoadMessages() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Colors.greenAccent,
            ),
          ),
          child: child!,
        );
      },
    );

    if (pickedDate == null) return;

    setState(() {
      _selectedDate = pickedDate;
      _loading = true;
      _messages.clear();
      _totalCredit = 0;
      _totalDebit = 0;
      _currentBalance = null;
    });

    await _loadMessages();
  }

  Future<void> _loadMessages() async {
    final permission = await Permission.sms.request();
    if (!permission.isGranted) {
      setState(() => _loading = false);
      return;
    }

    final allSms = await _query.querySms(
      kinds: [SmsQueryKind.inbox],
    );

    final filtered = allSms.where((msg) {
      final sender = msg.address ?? '';
      final date = msg.date;
      final body = msg.body ?? '';

      if (!sender.contains('RDCCBN')) return false;
      if (date == null || _selectedDate == null) return false;
      if (!date.isAfter(_selectedDate!)) return false;

      final amount = _extractTransactionAmount(body);
      if (amount <= 0) return false;

      return true;
    }).toList();

    filtered.sort((a, b) => b.date!.compareTo(a.date!));

    _calculateTotals(filtered);
    _extractCurrentBalanceFromLatestCard(filtered);

    setState(() {
      _messages = filtered;
      _loading = false;
    });
  }

  double _extractTransactionAmount(String body) {
    final regex = RegExp(
      r'(credited|debited).*?(RS|Rs|INR|₹)\.?\s*([\d,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    );

    final match = regex.firstMatch(body);
    if (match != null) {
      final clean = match.group(3)!.replaceAll(',', '');
      return double.tryParse(clean) ?? 0.0;
    }
    return 0.0;
  }

  double _extractBalanceFromBody(String body) {
    final regex = RegExp(
      r'your current balance is\s*(RS|Rs|INR|₹)\.?\s*([\d,]+(?:\.\d{1,2})?)',
      caseSensitive: false,
    );

    final match = regex.firstMatch(body);
    if (match != null) {
      final clean = match.group(2)!.replaceAll(',', '');
      return double.tryParse(clean) ?? 0.0;
    }
    return 0.0;
  }

  void _extractCurrentBalanceFromLatestCard(List<SmsMessage> messages) {
    if (messages.isEmpty) return;

    final latest = messages.first;
    final balance = _extractBalanceFromBody(latest.body ?? '');

    if (balance > 0) {
      _currentBalance = balance;
    }
  }

  String _extractAmountText(String body) {
    final value = _extractTransactionAmount(body);
    if (value <= 0) return '';
    return 'RS ${value.toStringAsFixed(0)}/-';
  }

  String _extractStatus(String body) {
    final lower = body.toLowerCase();
    if (lower.contains('credited')) return 'CREDITED';
    if (lower.contains('debited')) return 'DEBITED';
    return 'UNKNOWN';
  }

  void _calculateTotals(List<SmsMessage> messages) {
    double credit = 0;
    double debit = 0;

    for (final msg in messages) {
      final amount = _extractTransactionAmount(msg.body ?? '');
      final status = _extractStatus(msg.body ?? '');

      if (status == 'CREDITED') credit += amount;
      if (status == 'DEBITED') debit += amount;
    }

    _totalCredit = credit;
    _totalDebit = debit;
  }

  Color _statusColor(String status) {
    if (status == 'CREDITED') return Colors.greenAccent;
    if (status == 'DEBITED') return Colors.redAccent;
    return Colors.grey;
  }

  String _formatDate(DateTime date) {
    final d = date.toLocal();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text(
          'UPI transactions',
          style: TextStyle(color: Colors.greenAccent),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.calendar_month,
                color: Colors.greenAccent),
            onPressed: _pickDateAndLoadMessages,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
        children: [
          Container(
            margin: const EdgeInsets.all(12),
            padding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.greenAccent.withOpacity(0.6),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'TOTAL DEBIT\nRS ${_totalDebit.toStringAsFixed(0)}/-',
                  style: const TextStyle(
                    color: Colors.redAccent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'TOTAL CREDIT\nRS ${_totalCredit.toStringAsFixed(0)}/-',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: Colors.greenAccent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _messages.isEmpty
                ? const Center(
              child: Text(
                'No messages found',
                style: TextStyle(color: Colors.grey),
              ),
            )
                : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final msg = _messages[index];
                final status =
                _extractStatus(msg.body ?? '');

                return Container(
                  margin:
                  const EdgeInsets.symmetric(vertical: 10),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 20),
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color:
                      Colors.greenAccent.withOpacity(0.6),
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment:
                    MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _extractAmountText(msg.body ?? ''),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.greenAccent,
                        ),
                      ),
                      Text(
                        status,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: _statusColor(status),
                          decoration:
                          TextDecoration.underline,
                          decorationColor:
                          _statusColor(status),
                        ),
                      ),
                      Text(
                        msg.date != null
                            ? _formatDate(msg.date!)
                            : '',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: _currentBalance == null
          ? null
          : Container(
        padding:
        const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.black,
          border: Border(
            top: BorderSide(
              color: Colors.greenAccent.withOpacity(0.6),
              width: 1.2,
            ),
          ),
        ),
        child: Text(
          'Current Balance : RS ${_currentBalance!.toStringAsFixed(0)}/-',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.greenAccent,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
