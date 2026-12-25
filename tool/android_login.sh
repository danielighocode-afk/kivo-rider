# Lets the browser return to the app after Google sign-in.
M=android/app/src/main/AndroidManifest.xml
grep -q login-callback "$M" || sed -i 's|</activity>|<meta-data android:name="flutter_deeplinking_enabled" android:value="false"/>\n            <intent-filter><action android:name="android.intent.action.VIEW"/><category android:name="android.intent.category.DEFAULT"/><category android:name="android.intent.category.BROWSABLE"/><data android:scheme="com.kivo.rider" android:host="login-callback"/></intent-filter>\n        </activity>|' "$M"
