# Stage 1 · Discover — Systemd & Service Operations

> **အချိန်:** ၁၀ မိနစ် | **ရည်ရွယ်ချက်:** Service တစ်ခု မတက်တော့လျှင် ဘယ် command ၄ ခုနဲ့ ဘယ်လိုင်းတွေကို အရင်ဖတ်ရမလဲ နားလည်ရန်။

## Mental Model (အနှစ်ချုပ်)

Linux server တစ်လုံးတွင် background service များ (Nginx, PostgreSQL, APIs) ကို **PID 1 (`systemd`)** က စီမံခန့်ခွဲသည်။
- Custom service unit ဖိုင်များကို `/etc/systemd/system/<name>.service` တွင် ထားသည်။
- Unit ဖိုင် ပြင်ပြီးတိုင်း `sudo systemctl daemon-reload` မလုပ်ပါက `systemd` သည် configuration အဟောင်းကိုပဲ ဆက်သုံးနေမည်။
- Production server တွင် application service များကို **`root` ဖြင့် ဘယ်တော့မှ မ run ရ** — dedicated non-login system user (ဥပမာ `ltpulse`) ဖြင့်သာ run ရမည်။

## Atomic Inspection Commands (VM တွင် တစ်ခုချင်း စမ်းဖတ်ပါ)

1. **Service အခြေအနေ စစ်ခြင်း:**
   ```bash
   systemctl status sshd --no-pager
   ```
   - **ဖတ်ရမည့်အရာ:** `Loaded:` (enabled/disabled + unit path), `Active:` (`active (running)` vs `failed`), နှင့် `Main PID:`။

2. **Unit ဖိုင် အပြည့်အစုံ ဖတ်ခြင်း:**
   ```bash
   systemctl cat sshd --no-pager
   ```
   - **ဖတ်ရမည့်အရာ:** `[Unit]` (`After=network.target`), `[Service]` (`ExecStart=`, `User=`, `EnvironmentFile=`, `Restart=`), `[Install]` (`WantedBy=multi-user.target`)။

3. **Service တစ်ခုတည်း၏ Logs ဖတ်ခြင်း:**
   ```bash
   sudo journalctl -u sshd -n 15 --no-pager
   ```
   - **ဖတ်ရမည့်အရာ:** Crash ဖြစ်ချိန် error message (`No such file`, `Permission denied`, `Address already in use`) ကို ဤနေရာတွင် အတိအကျ တွေ့ရမည်။

4. **Listening Port နှင့် Process စစ်ခြင်း:**
   ```bash
   sudo ss -tlnp
   ```
   - **ဖတ်ရမည့်အရာ:** `Local Address:Port` (`127.0.0.1:PORT` vs `0.0.0.0:PORT`) နှင့် ညာဘက်ဆုံး `users:(("python3",pid=...))`။

> အသေးစိတ် theory ထပ်ဖတ်လိုပါက Linuxtro Reference **Ch.6 (User Space & systemd)** ကို ကြည့်ပါ။ အဆင်သင့်ဖြစ်လျှင် `sudo lt-lab start 01-systemd-service-ops` ဖြင့် Stage 2 (Build) စတင်ပါ။
