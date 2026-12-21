# Post-Mortem — `01-systemd-service-ops`

## Root Cause Summary (Stage 4 Cold Incident)
Incident တွင် တကယ့် production outage များ၌ တွဲဖြစ်တတ်သော ချို့ယွင်းချက် ၃ မျိုး ရောနေသည် —
1. **Broken Unit Definition:** `ExecStart` path မှားနေခြင်း (`srv.py` vs `server.py`), `User=root` ဖြင့် least-privilege ချိုးဖောက်ထားခြင်း, နှင့် `Restart=no` ကြောင့် auto-recovery ပိတ်နေခြင်း။
2. **Permission Mismatch:** Non-root user (`ltpulse`) သို့ ပြောင်းလိုက်ချိန်တွင် `/opt/lt-pulse/server.py` သည် `0600 root:root` ဖြစ်နေသဖြင့် Python က `[Errno 13] Permission denied` ဖြင့် crash ဖြစ်ခြင်း။
3. **Config Drift:** `/etc/lt-pulse/pulse.env` တွင် `PORT=8089`, `APP_ENV=staging` ဖြစ်နေသဖြင့် service တက်လာသော်လည်း expected port `8081` တွင် မပေါ်ခြင်း (`ss -tlnp` ဖြင့်သာ ချက်ချင်းမိနိုင်သည်)။

## Your Repeatable Triage Playbook (Service Down)
နောက်တစ်ခါ မည်သည့် Linux service ပျက်ပျက် ဤ ၅ ဆင့်အတိုင်း အမြဲစစ်ပါ —
1. `systemctl status <unit> --no-pager` — active/failed/enabled နှင့် `Main PID` စစ်။
2. `sudo journalctl -u <unit> -n 30 --no-pager` — exact crash error ဖတ်။
3. `systemctl cat <unit> --no-pager` — `ExecStart`, `User`, `EnvironmentFile`, `Restart`, drop-in overrides စစ်။
4. `ls -la <binary/script/env>` — service `User` က တကယ် ဖတ်/run ခွင့် ရှိမရှိ စစ်။
5. `sudo ss -tlnp` + `curl -i` — မှန်ကန်သော IP/Port တွင် တကယ် listen လုပ်ပြီး expected response ပြန်မပြန် စစ်။

## Production Prevention
- Unit ဖိုင်များကို Git တွင် သိမ်းပြီး `systemd-analyze verify /etc/systemd/system/<unit>.service` ဖြင့် syntax စစ်ပါ။
- App service များကို `root` ဖြင့် ဘယ်တော့မှ မ run ပါနှင့် (`User=` dedicated system user)။
- Unit ပြင်ပြီးတိုင်း `systemctl daemon-reload` ကို deployment automation (Stage 2 Ansible) ထဲ ထည့်ထားပါ။
