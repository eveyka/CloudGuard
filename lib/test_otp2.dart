import 'package:email_otp/email_otp.dart';

void main() async {
  EmailOTP.config(
    appName: 'CloudGuard',
    otpType: OTPType.numeric,
    emailTheme: EmailTheme.v1,
  );
  bool success = await EmailOTP.sendOTP(email: "test@example.com");
  print("Success: $success");
}
