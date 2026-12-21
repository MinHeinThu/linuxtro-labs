# Stage 2 · Build From Blueprint — `lt-pulse.service`

## Scenario
`/opt/lt-pulse/server.py` တွင် internal health API application code ကို ထည့်ပေးထားပြီးဖြစ်သည်။ ၎င်းသည် `PORT` နှင့် `APP_ENV` environment variables များကို ဖတ်၍ `127.0.0.1:<PORT>/health` တွင် JSON response ပြန်ပေးသည်။

သင့်တာဝန်မှာ ဤ app ကို **production-grade `systemd` service** တစ်ခုအဖြစ် အစမှအဆုံး ကိုယ်တိုင် တည်ဆောက်ရန် ဖြစ်သည်။

## Acceptance Criteria (Requirements Spec)

1. **Dedicated System User:**
   - `ltpulse` အမည်ရှိ non-root system user ဖန်တီးပါ (login shell သည် `/sbin/nologin` ဖြစ်ရမည်)။
2. **Environment Configuration:**
   - `/etc/lt-pulse/pulse.env` ဖိုင်တွင် `PORT=8081` နှင့် `APP_ENV=production` သတ်မှတ်ပါ။
   - World-writable (`o+w`) မဖြစ်စေရ။
3. **Systemd Service Unit (`/etc/systemd/system/lt-pulse.service`):**
   - `After=network.target`
   - `User=ltpulse` (root မသုံးရ)
   - `EnvironmentFile=/etc/lt-pulse/pulse.env`
   - `ExecStart=/usr/bin/python3 /opt/lt-pulse/server.py`
   - `Restart=on-failure` (crash ဖြစ်လျှင် အလိုအလျောက် ပြန်တက်ရန်)
   - `WantedBy=multi-user.target` ဖြင့် **enabled** လုပ်ထားပါ။
4. **Live Health Verification:**
   - `lt-pulse.service` သည် `active (running)` ဖြစ်ပြီး `ltpulse` user ဖြင့် run နေရမည်။
   - `curl -sS http://127.0.0.1:8081/health` သည် HTTP `200` နှင့် `"env": "production"` ပြန်ရမည်။

## Tool Palette (Copy-Paste မပေးပါ — လိုအပ်သည့် tools များ)
- User/Perm: `useradd`, `id`, `chmod`, `chown`
- Edit: `vi` / `nano`
- Service: `systemctl daemon-reload`, `systemctl enable --now`, `systemctl status`, `journalctl -u lt-pulse`
- Verify: `ps -o user,pid,cmd -p <PID>`, `ss -tlnp`, `curl -i http://127.0.0.1:8081/health`
