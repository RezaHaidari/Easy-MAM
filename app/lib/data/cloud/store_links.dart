/// Addresses on the EMS Store (the web's `lib/ops/store.ts`).
library;

const storeBaseUrl = 'https://store.easymediasuite.com';

/// Easy MAM Cloud's Store product, for servers that do not advertise theirs.
const easyMamCloudProductId = '4d716ac7-bc39-4f10-ae88-c83047a94732';

/// The Store product page, where a plan is chosen (the web's `storeUpgradePlanUrl`).
Uri storeUpgradePlanUrl(String? productId) =>
    Uri.parse('$storeBaseUrl/products/${Uri.encodeComponent(productId ?? easyMamCloudProductId)}');

/// The Store's sign-out page: ends the Store session, then returns to [returnTo].
Uri storeLogoutUrl(String returnTo) =>
    Uri.parse('$storeBaseUrl/logout').replace(queryParameters: {'redirect_uri': returnTo});
