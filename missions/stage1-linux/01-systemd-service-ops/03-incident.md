# Stage 4 · On-Call Incident Ticket — `lt-pulse` Service Outage

> **Severity:** P1 · Internal Health API Unreachable
> **Host:** This Rocky Linux VM | **Scope:** `lt-pulse.service`, `/etc/lt-pulse/`, `/opt/lt-pulse/`

## Symptom
Maintenance ပြုပြင်မှုတစ်ခု ပြီးနောက် `lt-pulse.service` သည် ပုံမှန်အလုပ်မလုပ်တော့ဘဲ monitoring probe ဖြစ်သော `http://127.0.0.1:8081/health` သို့ ချိတ်ဆက်၍ မရတော့ပါ။

## Acceptance Criteria (Ticket ပိတ်နိုင်ရန် လိုအပ်ချက်များ)
1. `lt-pulse.service` သည် `active (running)` ဖြစ်ပြီး reboot ပြီးနောက် ပြန်တက်နိုင်ရန် `enabled` ဖြစ်နေရမည်။
2. Service process သည် **non-root user (`ltpulse`)** ဖြင့်သာ run နေရမည် (`root` ဖြင့် run နေပါက security audit ကျမည်)။
3. Crash ဖြစ်ပါက အလိုအလျောက် ပြန်တက်နိုင်ရန် restart policy (`Restart=on-failure` သို့ `always`) မှန်ကန်ရမည်။
4. `http://127.0.0.1:8081/health` သည် HTTP `200` နှင့် `"status": "ok"`, `"env": "production"` ပြန်ပေးရမည်။
5. Application နှင့် config ဖိုင်များတွင် အန္တရာယ်ရှိသော world-writable permissions မရှိစေရ။

## Rules
- **Root cause ကို ကိုယ်တိုင် logs (`journalctl`), status (`systemctl`), permissions (`ls -la`), နှင့် sockets (`ss -tlnp`) တို့ဖြင့် စစ်ရှာပါ။**
- ပြီးလျှင် `sudo lt-lab check 01-systemd-service-ops` ဖြင့် အတည်ပြုပါ။
