# অটোমেটিক টাচলেস সোপ ডিসপেনসার — ল্যান্ডিং পেজ

এক পাতার বিক্রির পেজ (বাংলা)। এতে আছে পণ্যের ছবি (আঁকা), সাধারণ বোতলের সঙ্গে তুলনা, বৈশিষ্ট্য,
ব্যবহারের নিয়ম, স্পেসিফিকেশন, প্রশ্নোত্তর আর **ক্যাশ অন ডেলিভারি অর্ডার ফর্ম**। ফর্মে লাইভ হিসাব হয়
(পরিমাণ × দাম + ডেলিভারি চার্জ)। মোবাইলে নিচে সবসময় "অর্ডার করুন" বার থাকে।

## ফাইল

| ফাইল | কাজ |
| --- | --- |
| `public/index.html` | পুরো পেজ (ডিজাইন ও কোড সব এক ফাইলে) |
| `public/config.js` | **দাম, ডেলিভারি চার্জ, ফোন, WhatsApp, Google Sheet লিংক, Facebook Pixel** — শুধু এটি বদলালেই হবে |
| `google-apps-script/Code.gs` | অর্ডার Google Sheet-এ জমা রাখার স্ক্রিপ্ট |
| `deploy/setup-vps.sh` | Hostinger VPS-এ এক কমান্ডে পেজ বসানোর স্ক্রিপ্ট |

## ১. দাম ও নম্বর বসান — `public/config.js`

```js
price: 1290,        // বিক্রয় মূল্য
oldPrice: 1890,     // কেটে দেখানো আগের দাম (না চাইলে 0)
delivery: { inside: 70, outside: 130, ... },
phone: "01712345678",
whatsapp: "8801712345678",
sheetUrl: "https://script.google.com/macros/s/.../exec",
fbPixel: ""
```

এখনকার দাম (৳১,২৯০ / ৳১,৮৯০) আর ডেলিভারি চার্জ **নমুনা** — নিজেরগুলো বসান। `sheetUrl` বা `whatsapp`
কোনোটাই না থাকলে পেজের উপরে হলুদ "ডেমো মোড" লেখা দেখাবে, আর অর্ডার কোথাও জমা হবে না।

স্পেসিফিকেশন (৩৮০ মি.লি., IPX4, ০.২৫ সেকেন্ড ইত্যাদি) এই ধরনের ডিসপেনসারে সাধারণত যা থাকে তা দিয়ে লেখা —
আপনার সাপ্লায়ারের বক্সের সঙ্গে মিলিয়ে নিন; বদলাতে হলে `index.html`-এ "স্পেসিফিকেশন" অংশে লিখে দিন।

## ২. অর্ডার Google Sheet-এ আনুন (প্রস্তাবিত)

1. নতুন Google Sheet খুলুন → **Extensions → Apps Script**।
2. `google-apps-script/Code.gs`-এর পুরো কোড পেস্ট করে Save।
3. **Deploy → New deployment → Web app** — *Execute as: Me*, *Who has access: Anyone* → Deploy → অনুমতি দিন।
4. যে **Web app URL** পাবেন সেটি `config.js`-এর `sheetUrl`-এ বসান।

প্রতিটি অর্ডার `Orders` শিটে এক লাইনে আসবে: সময়, অর্ডার নম্বর (যেমন `SD261214-4821`), নাম, মোবাইল, ঠিকানা,
এলাকা, পরিমাণ, দাম, ডেলিভারি চার্জ, সর্বমোট, নোট, স্ট্যাটাস। হিসাব না মিললে স্ট্যাটাসে "হিসাব যাচাই করুন"
লেখা আসবে; একই অর্ডার দুবার এলে দ্বিতীয়বার লেখা হবে না। নতুন অর্ডারে ইমেইল চাইলে `Code.gs`-এ
`NOTIFY_EMAIL` বসান।

শুধু WhatsApp নম্বর দিলে (Sheet ছাড়া) ক্রেতা ফর্ম পূরণের পর অর্ডারের মেসেজটি WhatsApp-এ পাঠাবেন।
দুটোই দিলে অর্ডার Sheet-এ যাবে, আর ক্রেতা চাইলে WhatsApp-এ কপিও পাঠাতে পারবেন।

## ৩. Hostinger VPS-এ বসান

hPanel → **VPS → Manage → Browser terminal** খুলুন (অথবা নিজের কম্পিউটার থেকে `ssh root@VPS-IP`)।

**ডোমেইন ছাড়া** — পেজ খুলবে `http://VPS-IP`-এ:

```bash
curl -fsSL https://raw.githubusercontent.com/anayatllh/my-first-site/claude/brave-noether-ecs2el/soap-dispenser/deploy/setup-vps.sh | bash
```

**ডোমেইন ও ফ্রি HTTPS সহ** — আগে ডোমেইনের DNS-এ একটি **A record** VPS-এর IP-তে দিন, তারপর:

```bash
curl -fsSL https://raw.githubusercontent.com/anayatllh/my-first-site/claude/brave-noether-ecs2el/soap-dispenser/deploy/setup-vps.sh | bash -s -- yourdomain.com you@email.com
```

স্ক্রিপ্ট যা করে: nginx ইনস্টল করে (না থাকলে), GitHub থেকে `public/` ফোল্ডার নামিয়ে
**`/var/www/soap-dispenser`**-এ রাখে, nginx সেটিং লেখে, ফায়ারওয়ালে 80/443 খোলে, আর ডোমেইন দিলে
Let's Encrypt দিয়ে HTTPS বসায়।

**পরে দাম বা নম্বর বদলালে:** GitHub-এ `config.js` বদলে একই কমান্ড আবার চালান — শুধু ফাইল আপডেট হবে,
nginx ও SSL সেটিং আগের মতো থাকবে।

**hPanel-এর ফায়ারওয়াল:** VPS → Security → Firewall চালু থাকলে সেখানে HTTP (80) ও HTTPS (443) allow করুন।

### VPS-এ Coolify থাকলে

Coolify (বা অন্য Docker প্রক্সি) পোর্ট 80/443 দখল করে রাখে। স্ক্রিপ্ট সেটা চিনে নিয়ে Coolify-র কিছু
না বদলে পেজটা আলাদা একটি nginx কন্টেইনারে (`soap-dispenser`) চালায়, একই কমান্ডেই:

- `http://VPS-IP:8090` — সবসময় কাজ করবে
- `http://soap.VPS-IP.sslip.io` — Coolify-র প্রক্সি দিয়ে, পোর্ট নম্বর ছাড়া
- ডোমেইন দিলে (`... | bash -s -- yourdomain.com`) Coolify-র প্রক্সিই সেই ডোমেইনে HTTPS বসায়;
  ডোমেইনের DNS-এ A record VPS-এর IP-তে দিন

ফাইল থাকে `/var/www/soap-dispenser`-এ; আবার চালালে কন্টেইনার নতুন ফাইল নিয়ে আগের পোর্টেই চালু হয়।
কন্টেইনারটি Coolify-র ড্যাশবোর্ডে দেখাবে না — সরাতে চাইলে `docker rm -f soap-dispenser`।

### অন্য প্যানেল থাকলে (CloudPanel, CyberPanel ইত্যাদি)

স্ক্রিপ্ট কিছু না বদলে থেমে যায়, যাতে আগের সাইট না ভাঙে। তখন প্যানেলে একটি **Static site** বানিয়ে
`public/` ফোল্ডারের দুটি ফাইল (`index.html`, `config.js`) তার ডকুমেন্ট রুটে আপলোড করুন।

## Facebook বিজ্ঞাপন

`config.js`-এ `fbPixel`-এ Pixel ID দিলে পেজ নিজে থেকে `PageView`, `ViewContent`, ফর্ম শুরু করলে
`InitiateCheckout` আর অর্ডার হলে `Purchase` (টাকার অঙ্কসহ, BDT) ইভেন্ট পাঠাবে।
