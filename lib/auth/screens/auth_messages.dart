import '../auth_repository.dart';

String messageFor(AuthFailure failure) => switch (failure) {
  AuthFailure.invalidCredentials => 'Email or password is incorrect.',
  AuthFailure.emailTaken =>
    'That email already has an account. Log in instead.',
  AuthFailure.emailNotConfirmed => 'Confirm your email first, then log in.',
  AuthFailure.weakPassword => 'Choose a stronger password.',
  AuthFailure.samePassword => 'Choose a password different from your old one.',
  AuthFailure.invalidCode => 'That code is wrong or has expired.',
  AuthFailure.offline => 'No connection. Check your network and try again.',
  AuthFailure.rateLimited => 'Too many attempts. Wait a minute and try again.',
  AuthFailure.unknown => 'Something went wrong. Try again.',
};
