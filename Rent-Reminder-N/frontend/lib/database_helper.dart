import 'package:shared_preferences/shared_preferences.dart';
import 'bill_model.dart';
import 'dart:convert';

class DatabaseHelper {
  static const String _billsKey = 'local_bills';

  static Future<List<Bill>> getLocalBills() async {
    final prefs = await SharedPreferences.getInstance();
    final billsJson = prefs.getStringList(_billsKey) ?? [];

    return billsJson.map((str) {
      final Map<String, dynamic> data = jsonDecode(str);
      return Bill.fromJson(data);
    }).toList();
  }

  static Future<void> saveLocalBills(List<Bill> bills) async {
    final prefs = await SharedPreferences.getInstance();
    final billsJson = bills.map((bill) => jsonEncode(bill.toJson())).toList();
    await prefs.setStringList(_billsKey, billsJson);
  }

  static Future<void> addLocalBill(Bill bill) async {
    final bills = await getLocalBills();
    bill.id = bills.isEmpty ? 1 : (bills.last.id ?? 0) + 1;
    bills.add(bill);
    await saveLocalBills(bills);
  }

  static Future<void> updateLocalBill(Bill updatedBill) async {
    final bills = await getLocalBills();
    final index = bills.indexWhere((bill) => bill.id == updatedBill.id);
    if (index != -1) {
      bills[index] = updatedBill;
      await saveLocalBills(bills);
    }
  }

  static Future<void> deleteLocalBill(int id) async {
    final bills = await getLocalBills();
    bills.removeWhere((bill) => bill.id == id);
    await saveLocalBills(bills);
  }
}
