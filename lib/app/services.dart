import '../auction/data/auction_repository.dart';
import '../auth/auth_repository.dart';

/// What the app talks to.
class Services {
  const Services(this.auth, this.auctions);

  final AuthRepository auth;
  final AuctionRepository auctions;
}
