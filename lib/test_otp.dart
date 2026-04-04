import 'package:email_otp/email_otp.dart';

void main() async {
  EmailOTP.config(
    appName: 'CloudGuard',
    otpType: OTPType.numeric,
    emailTheme: EmailTheme.v1,
  );
  var v = EmailOTP.verifyOTP(otp: "123456");
  print(v.runtimeType);
}
