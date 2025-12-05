import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'bill_model.dart';
import 'bill_form.dart';
import 'notification_service.dart';
import 'database_helper.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:intl/intl.dart';
import 'package:flutter/foundation.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Bill> _bills = [];
  List<Bill> _currentMonthBills = [];
  List<dynamic> _notifications = [];
  List<Map<String, dynamic>> _monthlyStats = [];
  bool _isLoading = true;
  bool _useLocalStorage = false;
  final String _apiUrl =
      kIsWeb ? 'http://localhost:5000' : 'http://10.0.2.2:5000';

  @override
  void initState() {
    super.initState();
    _checkConnection();
    _loadData();
    _checkNotifications();
  }

  Future<void> _checkConnection() async {
    try {
      final response = await http.get(Uri.parse('$_apiUrl/'));
      if (response.statusCode == 200) {
        setState(() {
          _useLocalStorage = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _useLocalStorage = true;
      });
    }
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
    });

    try {
      if (_useLocalStorage) {
        await _loadLocalData();
      } else {
        await _loadRemoteData();
      }
    } catch (e) {
      await _loadLocalData();
    }

    if (!mounted) return;
    setState(() {
      _isLoading = false;
    });
  }

  Future<void> _loadRemoteData() async {
    try {
      final billsResponse = await http.get(Uri.parse('$_apiUrl/api/bills'));
      if (billsResponse.statusCode == 200) {
        final data = jsonDecode(billsResponse.body);
        if (data['success']) {
          _bills = (data['bills'] as List)
              .map((item) => Bill.fromJson(item))
              .toList();
        }
      }

      final monthResponse =
          await http.get(Uri.parse('$_apiUrl/api/bills/current-month'));
      if (monthResponse.statusCode == 200) {
        final data = jsonDecode(monthResponse.body);
        if (data['success']) {
          _currentMonthBills = (data['bills'] as List)
              .map((item) => Bill.fromJson(item))
              .toList();
        }
      }

      final statsResponse =
          await http.get(Uri.parse('$_apiUrl/api/statistics/monthly'));
      if (statsResponse.statusCode == 200) {
        final data = jsonDecode(statsResponse.body);
        if (data['success']) {
          final stats = data['statistics'];
          _monthlyStats = List.generate(
            stats['months'].length,
            (index) => {
              'month': stats['months'][index],
              'total': stats['totals'][index],
            },
          );
        }
      }
    } catch (e) {
      throw Exception('Failed to load remote data: $e');
    }
  }

  Future<void> _loadLocalData() async {
    _bills = await DatabaseHelper.getLocalBills();

    final now = DateTime.now();
    _currentMonthBills = _bills.where((bill) {
      return bill.dueDate.month == now.month && bill.dueDate.year == now.year;
    }).toList();

    _calculateMonthlyStats();
  }

  void _calculateMonthlyStats() {
    final Map<String, double> monthlyTotals = {};

    for (final bill in _bills) {
      final monthKey =
          '${bill.dueDate.year}-${bill.dueDate.month.toString().padLeft(2, '0')}';
      monthlyTotals.update(
        monthKey,
        (value) => value + bill.monthlyCost,
        ifAbsent: () => bill.monthlyCost,
      );
    }

    _monthlyStats = monthlyTotals.entries
        .map((entry) => {
              'month': entry.key,
              'total': entry.value,
            })
        .toList()
      ..sort((a, b) => (a['month'] as String).compareTo(b['month'] as String));
  }

  Future<void> _checkNotifications() async {
    if (_useLocalStorage) {
      _checkLocalNotifications();
    } else {
      await _checkRemoteNotifications();
    }
  }

  Future<void> _checkRemoteNotifications() async {
    try {
      final response = await http.get(Uri.parse('$_apiUrl/api/notifications'));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success']) {
          _notifications = data['notifications'];

          for (final notif in _notifications) {
            await NotificationService().showInstantNotification(
              title: 'Pengingat Tagihan',
              body: notif['message'],
            );
          }
        }
      }
    } catch (e) {
      _checkLocalNotifications();
    }
  }

  void _checkLocalNotifications() {
    _notifications = [];

    for (final bill in _bills) {
      final daysLeft = bill.daysUntilDue;
      if (daysLeft >= 0 && daysLeft <= 10) {
        String message = '';
        if (daysLeft == 10) {
          message = 'Tagihan ${bill.name} jatuh tempo dalam 10 hari';
        } else if (daysLeft == 5) {
          message = 'Tagihan ${bill.name} jatuh tempo dalam 5 hari';
        } else if (daysLeft == 3) {
          message = 'Tagihan ${bill.name} jatuh tempo dalam 3 hari';
        } else if (daysLeft == 0) {
          message = 'Tagihan ${bill.name} jatuh tempo hari ini!';
        }

        if (message.isNotEmpty) {
          _notifications.add({
            'message': message,
            'days_left': daysLeft,
            'bill': bill.toJson(),
          });

          NotificationService().showInstantNotification(
            title: 'Pengingat Tagihan',
            body: message,
          );
        }
      }
    }
  }

  Future<void> _addBill(Bill bill) async {
    if (_useLocalStorage) {
      await DatabaseHelper.addLocalBill(bill);
    } else {
      try {
        final response = await http.post(
          Uri.parse('$_apiUrl/api/bills'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(bill.toJson()),
        );

        if (response.statusCode != 201) {
          await DatabaseHelper.addLocalBill(bill);
        }
      } catch (e) {
        await DatabaseHelper.addLocalBill(bill);
      }
    }

    await _loadData();
    if (!mounted) return;
    _checkNotifications();
  }

  Future<void> _updateBill(Bill bill) async {
    if (_useLocalStorage) {
      await DatabaseHelper.updateLocalBill(bill);
    } else {
      try {
        final response = await http.put(
          Uri.parse('$_apiUrl/api/bills/${bill.id}'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(bill.toJson()),
        );

        if (response.statusCode != 200) {
          await DatabaseHelper.updateLocalBill(bill);
        }
      } catch (e) {
        await DatabaseHelper.updateLocalBill(bill);
      }
    }

    await _loadData();
    _checkNotifications();
  }

  Future<void> _deleteBill(int id) async {
    if (_useLocalStorage) {
      await DatabaseHelper.deleteLocalBill(id);
    } else {
      try {
        final response = await http.delete(
          Uri.parse('$_apiUrl/api/bills/$id'),
        );

        if (response.statusCode != 200) {
          await DatabaseHelper.deleteLocalBill(id);
        }
      } catch (e) {
        await DatabaseHelper.deleteLocalBill(id);
      }
    }

    await _loadData();
  }

  void _showBillForm({Bill? bill}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => BillForm(
        bill: bill,
        onSubmit: bill == null ? _addBill : _updateBill,
      ),
    );
  }

  double _getTotalMonthlyCost() {
    return _currentMonthBills.fold(
      0,
      (sum, bill) => sum + bill.monthlyCost,
    );
  }

  Widget _buildExpenseChart() {
    if (_monthlyStats.isEmpty) {
      return Container(
        height: 180,
        decoration: BoxDecoration(
          color: Colors.grey[50],
          borderRadius: BorderRadius.circular(16),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.analytics_outlined, size: 48, color: Colors.grey[400]),
              const SizedBox(height: 8),
              Text(
                'Tidak ada data statistik',
                style: TextStyle(color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      height: 220,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SfCartesianChart(
          margin: const EdgeInsets.all(8),
          plotAreaBorderWidth: 0,
          primaryXAxis: CategoryAxis(
            labelRotation: -45,
            majorGridLines: const MajorGridLines(width: 0),
            axisLine: const AxisLine(width: 0),
            labelStyle: TextStyle(
              color: Colors.grey[700],
              fontSize: 12,
            ),
          ),
          primaryYAxis: NumericAxis(
            numberFormat: NumberFormat.compactSimpleCurrency(locale: 'id_ID'),
            majorGridLines:
                const MajorGridLines(width: 0.5, color: Color(0xFFF0F0F0)),
            axisLine: const AxisLine(width: 0),
            labelStyle: TextStyle(
              color: Colors.grey[700],
              fontSize: 11,
            ),
          ),
          series: <CartesianSeries>[
            LineSeries<Map<String, dynamic>, String>(
              dataSource: _monthlyStats,
              xValueMapper: (data, _) => data['month'],
              yValueMapper: (data, _) => data['total'],
              markerSettings: const MarkerSettings(
                isVisible: true,
                shape: DataMarkerType.circle,
                height: 8,
                width: 8,
              ),
              dataLabelSettings: const DataLabelSettings(
                isVisible: true,
                labelAlignment: ChartDataLabelAlignment.top,
                textStyle: TextStyle(fontSize: 10, fontWeight: FontWeight.w500),
              ),
              color: const Color(0xFF6366F1),
              width: 2.5,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotifications() {
    if (_notifications.isEmpty) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.grey[50],
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.grey[200],
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.notifications_none, color: Colors.grey[600]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Tidak ada notifikasi',
                style: TextStyle(
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 15,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.notifications_active,
                      size: 20, color: Color(0xFF6366F1)),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Pengingat',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _notifications.length.toString(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          ..._notifications.map((notification) => Container(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {},
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: _getNotificationColor(notification['days_left']),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _getNotificationBorderColor(
                              notification['days_left']),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.notifications,
                              color: _getNotificationIconColor(
                                  notification['days_left']),
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  notification['message'],
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                    color: Color(0xFF1F2937),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${notification['days_left']} hari lagi',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[600],
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right,
                            color: Colors.grey[400],
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )),
        ],
      ),
    );
  }

  Color _getNotificationColor(int daysLeft) {
    if (daysLeft == 0) return const Color(0xFFFEF2F2);
    if (daysLeft <= 3) return const Color(0xFFFFFBEB);
    if (daysLeft <= 5) return const Color(0xFFFEFCE8);
    return const Color(0xFFEFF6FF);
  }

  Color _getNotificationBorderColor(int daysLeft) {
    if (daysLeft == 0) return const Color(0xFFFECACA);
    if (daysLeft <= 3) return const Color(0xFFFDE68A);
    if (daysLeft <= 5) return const Color(0xFFFEF08A);
    return const Color(0xFFBFDBFE);
  }

  Color _getNotificationIconColor(int daysLeft) {
    if (daysLeft == 0) return const Color(0xFFDC2626);
    if (daysLeft <= 3) return const Color(0xFFD97706);
    if (daysLeft <= 5) return const Color(0xFFCA8A04);
    return const Color(0xFF2563EB);
  }

  Widget _buildBillsList() {
    if (_currentMonthBills.isEmpty) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(
          color: Colors.grey[50],
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.receipt_long_outlined,
                size: 48, color: Colors.grey[400]),
            const SizedBox(height: 12),
            Text(
              'Tidak ada tagihan bulan ini',
              style: TextStyle(
                color: Colors.grey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tambahkan tagihan untuk memulai',
              style: TextStyle(
                color: Colors.grey[500],
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: _currentMonthBills.map((bill) {
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => _showBillForm(bill: bill),
              onLongPress: () => _showDeleteDialog(bill),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.03),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                  border: Border.all(
                    color: bill.statusColor.withOpacity(0.1),
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: bill.statusColor.withOpacity(0.08),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _getBillIcon(bill.type),
                        color: bill.statusColor,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  bill.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                    color: Color(0xFF1F2937),
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: bill.statusColor.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  bill.type,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: bill.statusColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Jatuh tempo: ${bill.formattedDueDate}',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[600],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: bill.statusColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                bill.dueStatus,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: bill.statusColor,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          NumberFormat.compactCurrency(
                            locale: 'id_ID',
                            symbol: 'Rp',
                            decimalDigits: 0,
                          ).format(bill.monthlyCost),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '/bulan',
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.grey[500],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  void _showDeleteDialog(Bill bill) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        child: Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.delete_outline,
                  color: Colors.red,
                  size: 32,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Hapus Tagihan?',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1F2937),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Yakin ingin menghapus tagihan "${bill.name}"?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey[600],
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        side: BorderSide(color: Colors.grey[300]!),
                      ),
                      child: const Text(
                        'Batal',
                        style: TextStyle(
                          color: Color(0xFF6B7280),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        _deleteBill(bill.id!);
                        Navigator.pop(context);
                      },
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text(
                        'Hapus',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _getBillIcon(String type) {
    switch (type) {
      case 'Sewa':
        return Icons.home_outlined;
      case 'Listrik':
        return Icons.bolt_outlined;
      case 'Air':
        return Icons.water_drop_outlined;
      case 'Internet':
        return Icons.wifi_outlined;
      case 'Gas':
        return Icons.gas_meter_outlined;
      case 'Telepon':
        return Icons.phone_outlined;
      default:
        return Icons.receipt_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        title: const Text(
          'Rent Reminder',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 20,
          ),
        ),
        centerTitle: false,
        elevation: 0,
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1F2937),
        actions: [
          IconButton(
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F6),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.refresh, size: 20),
            ),
            onPressed: _loadData,
            tooltip: 'Refresh',
          ),
          if (_useLocalStorage)
            Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.withOpacity(0.2)),
              ),
              child: Row(
                children: [
                  Icon(Icons.storage, size: 14, color: Colors.orange),
                  const SizedBox(width: 6),
                  const Text(
                    'Lokal',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.orange,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      body: _isLoading
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 15,
                        ),
                      ],
                    ),
                    child: const CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Color(0xFF6366F1),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Memuat data...',
                    style: TextStyle(
                      color: Color(0xFF6B7280),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            )
          : CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header dengan total pengeluaran
                      Container(
                        margin: const EdgeInsets.all(16),
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFF6366F1),
                              Color(0xFF8B5CF6),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF6366F1).withOpacity(0.3),
                              blurRadius: 25,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Total Bulan Ini',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Colors.white70,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    NumberFormat.currency(
                                      locale: 'id_ID',
                                      symbol: 'Rp ',
                                      decimalDigits: 0,
                                    ).format(_getTotalMonthlyCost()),
                                    style: const TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      height: 1.1,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: const BoxDecoration(
                                            color: Colors.white,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '${_currentMonthBills.length} tagihan',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: Colors.white,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 20),
                            ElevatedButton.icon(
                              onPressed: () => _showBillForm(),
                              icon: const Icon(Icons.add, size: 20),
                              label: const Text('Tambah',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w600)),
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                backgroundColor: Colors.white,
                                foregroundColor: const Color(0xFF6366F1),
                                elevation: 0,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 8),

                      // Notifications
                      _buildNotifications(),

                      const SizedBox(height: 24),

                      // Grafik pengeluaran
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981)
                                        .withOpacity(0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.analytics_outlined,
                                    size: 20,
                                    color: Color(0xFF10B981),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                const Text(
                                  'Grafik Pengeluaran',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF1F2937),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _buildExpenseChart(),
                          ],
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Daftar tagihan
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF8B5CF6).withOpacity(0.1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.receipt_long_outlined,
                                size: 20,
                                color: Color(0xFF8B5CF6),
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              'Tagihan Bulan Ini',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1F2937),
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${_currentMonthBills.length} item',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey[600],
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 12),
                    ],
                  ),
                ),
                SliverList(
                  delegate: SliverChildListDelegate([
                    _buildBillsList(),
                    const SizedBox(height: 80),
                  ]),
                ),
              ],
            ),
      floatingActionButton: Container(
        margin: const EdgeInsets.only(bottom: 16),
        child: FloatingActionButton.extended(
          onPressed: () => _showBillForm(),
          backgroundColor: const Color(0xFF6366F1),
          foregroundColor: Colors.white,
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          icon: const Icon(Icons.add, size: 22),
          label: const Text('Tambah Tagihan',
              style: TextStyle(fontWeight: FontWeight.w600)),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }
}
