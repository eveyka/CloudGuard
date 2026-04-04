import 'package:email_otp/email_otp.dart';

void main() async {
  EmailOTP.config(
    appEmail: "no-reply@cloudguard.com",
    appName: "CloudGuard",
    otpLength: 6,
    otpType: OTPType.numeric,
  );
  bool success = await EmailOTP.sendOTP(email: "test@example.com");
  print("Success: $success");
}
