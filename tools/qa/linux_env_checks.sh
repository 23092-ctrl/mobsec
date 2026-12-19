#!/bin/sh
# Checks of the app's Linux environment, run INSIDE the app's Alpine (proot) on the device:
#   adb shell "su <app-uid> /data/local/tmp/inapp.sh 'sh /root/linux_env_checks.sh'"
# Prints one line per check: PASS/FAIL name (detail). Exit code = number of failures.
fails=0
check() { name=$1; shift; if out=$(sh -c "$*" 2>&1); then echo "PASS $name"; else echo "FAIL $name ($out)"; fails=$((fails+1)); fi; }
T=/root/qa-linux-check; rm -rf $T; mkdir -p $T && cd $T || exit 99
check os_release      'grep -q "Alpine Linux" /etc/os-release'
check uid_root        '[ "$(id -u)" = 0 ]'
check shell_builtins  '[ "$(echo hi | tr h H)" = Hi ]'
check file_create     'echo hello > a.txt && [ -f a.txt ]'
check file_modify     'echo world >> a.txt && [ "$(wc -l < a.txt)" = 2 ]'
check file_rename     'mv a.txt b.txt && [ -f b.txt ] && [ ! -e a.txt ]'
check file_delete     'rm b.txt && [ ! -e b.txt ]'
check dirs            'mkdir -p d/e/f && cd d/e/f && [ "$(basename $(pwd))" = f ]'
check symlink         'echo x > t && ln -s t l && [ "$(cat l)" = x ]'
check hardlink        'echo y > h1 && ln h1 h2 && [ "$(cat h2)" = y ]'
check chmod_exec      'printf "#!/bin/sh\necho ran\n" > s.sh && chmod +x s.sh && [ "$(./s.sh)" = ran ]'
check chmod_mode      'touch m && chmod 640 m && [ "$(stat -c %a m)" = 640 ]'
check no_exec_denied  'printf "#!/bin/sh\necho x\n" > n.sh && chmod 644 n.sh && ! ./n.sh 2>/dev/null'
check pipes           '[ "$(printf "b\na\nb\n" | sort | uniq -c | sort -rn | head -1 | awk "{print \$1}")" = 2 ]'
check background_job  'sleep 30 & p=$!; kill -0 $p && kill $p'
check ps_lists        'ps | grep -q "[p]s"'
check python3         'python3 -c "import hashlib,socket,json; print(hashlib.sha256(b\"x\").hexdigest()[:8])" | grep -q 2d711642'
check loopback_tcp    'python3 -m http.server 18080 --bind 127.0.0.1 >/dev/null 2>&1 & p=$!; sleep 1.5; curl -s -o /dev/null -w %{http_code} http://127.0.0.1:18080/ | grep -q 200; r=$?; kill $p; exit $r'
check tar_gzip        'mkdir z && echo q > z/q && tar czf z.tgz z && rm -r z && tar xzf z.tgz && [ -f z/q ]'
check unzip           'echo u > u.txt && zip -q u.zip u.txt && rm u.txt && unzip -q u.zip && [ -f u.txt ]'
check sha256sum       'echo -n abc | sha256sum | grep -q ^ba7816bf'
check apk_db          'apk info -e busybox >/dev/null'
check tools_present   'for t in curl nmap nc python3 john hydra ffuf tcpdump strings xxd file unzip; do command -v $t >/dev/null || { echo missing $t; exit 1; }; done'
check missing_cmd_err 'out=$(nonexistent_cmd_xyz 2>&1); echo "$out" | grep -q "not found"'
check bad_path_err    '! cat /no/such/file 2>/dev/null'
check disk_free       '[ "$(df -m / | awk "NR==2{print \$4}")" -gt 100 ]'
check tmp_writable    'f=$(mktemp) && echo t > $f && rm $f'
check dev_urandom     '[ "$(head -c 16 /dev/urandom | wc -c)" = 16 ]'
cd /root && rm -rf $T
echo "failures: $fails"
exit $fails
