/**
 * ল্যান্ডিং পেজের অর্ডার Google Sheet-এ জমা রাখে।
 *
 * সেটআপ (একবারই করতে হবে):
 *  1. নতুন একটি Google Sheet খুলুন → Extensions → Apps Script।
 *  2. এই ফাইলের পুরো কোড পেস্ট করে Save করুন।
 *  3. Deploy → New deployment → Type: Web app
 *       Execute as: Me   |   Who has access: Anyone
 *  4. Deploy চাপুন, অনুমতি দিন, তারপর যে Web app URL পাবেন সেটি
 *     public/config.js ফাইলের sheetUrl-এ বসান।
 *
 * কোড বদলালে: Deploy → Manage deployments → ✏️ → Version: New version → Deploy
 * (তাহলে URL একই থাকবে)।
 */

const SHEET_NAME = 'Orders';
const NOTIFY_EMAIL = '';   // নতুন অর্ডারে ইমেইল পেতে চাইলে এখানে ইমেইল লিখুন
const HEADERS = ['সময়', 'অর্ডার নম্বর', 'নাম', 'মোবাইল', 'ঠিকানা', 'এলাকা', 'পরিমাণ',
                 'একক দাম', 'ডেলিভারি চার্জ', 'সর্বমোট', 'নোট', 'স্ট্যাটাস', 'পেজ'];

function doPost(e) {
  const p = (e && e.parameter) || {};
  const phone = String(p.phone || '').replace(/\D/g, '').replace(/^88/, '');

  // স্প্যাম ও ভুল তথ্য বাদ
  if (p.website) return json_({ ok: false });
  if (!/^01[3-9]\d{8}$/.test(phone) || !clean_(p.name) || !clean_(p.address)) {
    return json_({ ok: false, error: 'invalid' });
  }

  const qty = Math.min(50, Math.max(1, Math.round(num_(p.qty)) || 1));
  const price = num_(p.price);
  const delivery = num_(p.delivery);
  const total = num_(p.total);
  // পেজ থেকে আসা হিসাব মিলিয়ে দেখা — না মিললে স্ট্যাটাসে সতর্কতা
  const status = (qty * price + delivery === total) ? 'নতুন' : 'নতুন — হিসাব যাচাই করুন';

  const lock = LockService.getScriptLock();
  lock.waitLock(10000);
  try {
    const sh = sheet_();
    const id = clean_(p.id);
    // একই অর্ডার দুবার এলে আবার লিখবে না
    if (id && sh.getRange('B:B').createTextFinder(id).matchEntireCell(true).findNext()) {
      return json_({ ok: true, duplicate: true });
    }
    sh.appendRow([new Date(), id, clean_(p.name), "'" + phone, clean_(p.address),
                  clean_(p.areaLabel || p.area), qty, price, delivery, total,
                  clean_(p.note), status, clean_(p.page)]);
  } finally {
    lock.releaseLock();
  }

  if (NOTIFY_EMAIL) {
    MailApp.sendEmail(NOTIFY_EMAIL, 'নতুন অর্ডার ' + clean_(p.id),
      [clean_(p.name), phone, clean_(p.address), 'পরিমাণ: ' + qty, 'সর্বমোট: ৳' + total].join('\n'));
  }
  return json_({ ok: true });
}

// ব্রাউজারে URL খুললে চালু আছে কি না দেখাবে
function doGet() {
  return ContentService.createTextOutput('অর্ডার নেওয়ার স্ক্রিপ্ট চালু আছে।');
}

function sheet_() {
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  let sh = ss.getSheetByName(SHEET_NAME);
  if (!sh) {
    sh = ss.insertSheet(SHEET_NAME);
    sh.appendRow(HEADERS);
    sh.setFrozenRows(1);
    sh.getRange(1, 1, 1, HEADERS.length).setFontWeight('bold');
    sh.getRange('A:A').setNumberFormat('dd-mm-yyyy hh:mm');
    sh.getRange('H:J').setNumberFormat('#,##0');
  }
  return sh;
}

// লেখা পরিষ্কার করা; = + - @ দিয়ে শুরু হলে Sheet যেন ফর্মুলা না ভাবে
function clean_(v) {
  let s = String(v == null ? '' : v).trim().slice(0, 500);
  if (/^[=+\-@]/.test(s)) s = "'" + s;
  return s;
}

function num_(v) {
  const n = Number(String(v == null ? '' : v).replace(/[^\d.]/g, ''));
  return isFinite(n) ? n : 0;
}

function json_(o) {
  return ContentService.createTextOutput(JSON.stringify(o)).setMimeType(ContentService.MimeType.JSON);
}
