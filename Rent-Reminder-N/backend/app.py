from flask import Flask, request, jsonify
from flask_cors import CORS
import mysql.connector
from datetime import datetime, timedelta
import os
from dotenv import load_dotenv

load_dotenv()

app = Flask(__name__)
CORS(app)  # Izinkan request dari Flutter

# Konfigurasi database
db_config = {
    'host': os.getenv('DB_HOST', 'localhost'),
    'user': os.getenv('DB_USER', 'root'),
    'password': os.getenv('DB_PASSWORD', ''),
    'database': os.getenv('DB_NAME', 'rent_reminder'),
    'port': os.getenv('DB_PORT', 3306)
}

def get_db_connection():
    return mysql.connector.connect(**db_config)

@app.route('/')
def home():
    return jsonify({"message": "Rent Reminder API", "status": "running"})

# CREATE - Tambah tagihan baru
@app.route('/api/bills', methods=['POST'])
def create_bill():
    try:
        data = request.json
        connection = get_db_connection()
        cursor = connection.cursor()
        
        query = """
            INSERT INTO bills (name, type, monthly_cost, due_date)
            VALUES (%s, %s, %s, %s)
        """
        values = (
            data['name'],
            data['type'],
            data['monthly_cost'],
            data['due_date']
        )
        
        cursor.execute(query, values)
        connection.commit()
        bill_id = cursor.lastrowid
        
        cursor.close()
        connection.close()
        
        return jsonify({
            "success": True,
            "message": "Tagihan berhasil ditambahkan",
            "id": bill_id
        }), 201
        
    except Exception as e:
        return jsonify({"success": False, "error": str(e)}), 500

# READ - Ambil semua tagihan
@app.route('/api/bills', methods=['GET'])
def get_bills():
    try:
        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)
        
        cursor.execute("SELECT * FROM bills ORDER BY due_date")
        bills = cursor.fetchall()
        
        # Konversi decimal ke float untuk JSON
        for bill in bills:
            bill['monthly_cost'] = float(bill['monthly_cost'])
            bill['due_date'] = bill['due_date'].isoformat()
            bill['created_at'] = bill['created_at'].isoformat()
        
        cursor.close()
        connection.close()
        
        return jsonify({"success": True, "bills": bills})
        
    except Exception as e:
        return jsonify({"success": False, "error": str(e)}), 500

# READ - Ambil tagihan berdasarkan ID
@app.route('/api/bills/<int:bill_id>', methods=['GET'])
def get_bill(bill_id):
    try:
        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)
        
        cursor.execute("SELECT * FROM bills WHERE id = %s", (bill_id,))
        bill = cursor.fetchone()
        
        if bill:
            bill['monthly_cost'] = float(bill['monthly_cost'])
            bill['due_date'] = bill['due_date'].isoformat()
            bill['created_at'] = bill['created_at'].isoformat()
        
        cursor.close()
        connection.close()
        
        if bill:
            return jsonify({"success": True, "bill": bill})
        else:
            return jsonify({"success": False, "error": "Tagihan tidak ditemukan"}), 404
            
    except Exception as e:
        return jsonify({"success": False, "error": str(e)}), 500

# UPDATE - Update tagihan
@app.route('/api/bills/<int:bill_id>', methods=['PUT'])
def update_bill(bill_id):
    try:
        data = request.json
        connection = get_db_connection()
        cursor = connection.cursor()
        
        query = """
            UPDATE bills 
            SET name = %s, type = %s, monthly_cost = %s, due_date = %s
            WHERE id = %s
        """
        values = (
            data['name'],
            data['type'],
            data['monthly_cost'],
            data['due_date'],
            bill_id
        )
        
        cursor.execute(query, values)
        connection.commit()
        
        cursor.close()
        connection.close()
        
        if cursor.rowcount > 0:
            return jsonify({
                "success": True,
                "message": "Tagihan berhasil diupdate"
            })
        else:
            return jsonify({"success": False, "error": "Tagihan tidak ditemukan"}), 404
            
    except Exception as e:
        return jsonify({"success": False, "error": str(e)}), 500

# DELETE - Hapus tagihan
@app.route('/api/bills/<int:bill_id>', methods=['DELETE'])
def delete_bill(bill_id):
    try:
        connection = get_db_connection()
        cursor = connection.cursor()
        
        cursor.execute("DELETE FROM bills WHERE id = %s", (bill_id,))
        connection.commit()
        
        cursor.close()
        connection.close()
        
        if cursor.rowcount > 0:
            return jsonify({
                "success": True,
                "message": "Tagihan berhasil dihapus"
            })
        else:
            return jsonify({"success": False, "error": "Tagihan tidak ditemukan"}), 404
            
    except Exception as e:
        return jsonify({"success": False, "error": str(e)}), 500

# Ambil tagihan bulan ini
@app.route('/api/bills/current-month', methods=['GET'])
def get_current_month_bills():
    try:
        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)

        today = datetime.now()

        query = """
            SELECT *
            FROM bills
            WHERE MONTH(due_date) = %s
            AND YEAR(due_date) = %s
            ORDER BY due_date
        """
        cursor.execute(query, (today.month, today.year))
        bills = cursor.fetchall()

        for bill in bills:
            bill['monthly_cost'] = float(bill['monthly_cost'])
            bill['due_date'] = bill['due_date'].isoformat()

        cursor.close()
        connection.close()

        return jsonify({"success": True, "bills": bills})

    except Exception as e:
        return jsonify({"success": False, "error": str(e)}), 500

# Statistik pengeluaran per bulan
@app.route('/api/statistics/monthly', methods=['GET'])
def get_monthly_statistics():
    try:
        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)
        
        # Ambil 6 bulan terakhir
        query = """
            SELECT 
                DATE_FORMAT(due_date, '%Y-%m') as month,
                SUM(monthly_cost) as total
            FROM bills
            WHERE due_date >= DATE_SUB(CURDATE(), INTERVAL 6 MONTH)
            GROUP BY DATE_FORMAT(due_date, '%Y-%m')
            ORDER BY month
        """
        
        cursor.execute(query)
        statistics = cursor.fetchall()
        
        # Format data untuk chart
        months = []
        totals = []
        
        for stat in statistics:
            months.append(stat['month'])
            totals.append(float(stat['total']))
        
        cursor.close()
        connection.close()
        
        return jsonify({
            "success": True,
            "statistics": {
                "months": months,
                "totals": totals
            }
        })
        
    except Exception as e:
        return jsonify({"success": False, "error": str(e)}), 500

# Cek notifikasi (10/5/3 hari sebelum jatuh tempo)
@app.route('/api/notifications', methods=['GET'])
def get_notifications():
    try:
        connection = get_db_connection()
        cursor = connection.cursor(dictionary=True)
        
        today = datetime.now().date()
        
        # Cek tagihan yang jatuh tempo dalam 10, 5, dan 3 hari ke depan
        query = """
            SELECT *, 
                DATEDIFF(due_date, CURDATE()) as days_left
            FROM bills
            WHERE due_date >= CURDATE() 
                AND DATEDIFF(due_date, CURDATE()) <= 10
            ORDER BY due_date
        """
        
        cursor.execute(query)
        upcoming_bills = cursor.fetchall()
        
        notifications = []
        for bill in upcoming_bills:
            days_left = bill['days_left']
            if days_left in [3, 5, 10]:
                bill['monthly_cost'] = float(bill['monthly_cost'])
                bill['due_date'] = bill['due_date'].isoformat()
                
                if days_left == 10:
                    message = f"Tagihan {bill['name']} jatuh tempo dalam 10 hari"
                elif days_left == 5:
                    message = f"Tagihan {bill['name']} jatuh tempo dalam 5 hari"
                elif days_left == 3:
                    message = f"Tagihan {bill['name']} jatuh tempo dalam 3 hari"
                else:
                    message = f"Tagihan {bill['name']} jatuh tempo dalam {days_left} hari"
                
                notifications.append({
                    "bill": bill,
                    "message": message,
                    "days_left": days_left
                })
        
        cursor.close()
        connection.close()
        
        return jsonify({
            "success": True,
            "notifications": notifications,
            "count": len(notifications)
        })
        
    except Exception as e:
        return jsonify({"success": False, "error": str(e)}), 500

if __name__ == '__main__':
    app.run(debug=True, host='0.0.0.0', port=5000)