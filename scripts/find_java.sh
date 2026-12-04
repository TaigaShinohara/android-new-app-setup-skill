# Sets JDK to the first JDK whose java actually runs (java_home may return an Intel build that cannot start).
JDK=""
for d in "${JAVA_HOME:-}" /Library/Java/JavaVirtualMachines/*/Contents/Home "/Applications/Android Studio.app/Contents/jbr/Contents/Home" "$(/usr/libexec/java_home 2>/dev/null)"; do
  if [ -n "$d" ] && "$d/bin/java" -version >/dev/null 2>&1 && [ -x "$d/bin/keytool" ]; then JDK=$d; break; fi
done
