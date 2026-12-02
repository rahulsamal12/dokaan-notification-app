import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/order_models.dart';
import '../providers/auth_provider.dart';
import '../providers/order_provider.dart';
import '../theme/app_theme.dart';

class OrdersDashboardScreen extends StatefulWidget {
  const OrdersDashboardScreen({super.key});

  @override
  State<OrdersDashboardScreen> createState() => _OrdersDashboardScreenState();
}

class _OrdersDashboardScreenState extends State<OrdersDashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final orderProvider = Provider.of<OrderProvider>(context, listen: false);

      // Default to Pending tab upon fresh launch
      orderProvider.setTabIndex(0);

      // Initialize store isolation and fetch orders
      if (auth.selectedStore != null) {
        orderProvider.setActiveStore(
          auth.selectedStore!.id,
          initialOnlineStatus: auth.selectedStore!.isOnline,
        );
      } else {
        orderProvider.loadStoreAvailabilityStatus();
        orderProvider.fetchOrders();
      }
    });
  }

  void _showStoreSelector(
    BuildContext context,
    AuthProvider auth,
    OrderProvider orderProvider,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: 20.0,
              horizontal: 16.0,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.storefront_rounded,
                      color: AppTheme.primaryPurple,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Select Store',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryText,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (auth.stores.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text('No stores found under this vendor account.'),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: auth.stores.length,
                      separatorBuilder: (_, __) => const Divider(
                        height: 1,
                        color: AppTheme.dividerColor,
                      ),
                      itemBuilder: (context, index) {
                        final store = auth.stores[index];
                        final isSelected = auth.selectedStore?.id == store.id;

                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          leading: CircleAvatar(
                            backgroundColor: isSelected
                                ? AppTheme.primaryPurple.withValues(alpha: 0.15)
                                : AppTheme.lightLavender,
                            child: Icon(
                              Icons.store,
                              color: isSelected
                                  ? AppTheme.primaryPurple
                                  : AppTheme.secondaryText,
                            ),
                          ),
                          title: Text(
                            store.name,
                            style: TextStyle(
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: isSelected
                                  ? AppTheme.primaryPurple
                                  : AppTheme.primaryText,
                            ),
                          ),
                          subtitle: Text(
                            'Store ID: ${store.id} • ${store.city ?? "Odisha"}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.secondaryText,
                            ),
                          ),
                          trailing: isSelected
                              ? const Icon(
                                  Icons.check_circle,
                                  color: AppTheme.primaryPurple,
                                )
                              : null,
                          onTap: () {
                            auth.selectStore(store);
                            orderProvider.setActiveStore(
                              store.id,
                              initialOnlineStatus: store.isOnline,
                            );
                            Navigator.pop(ctx);
                          },
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showLogoutDialog(
    BuildContext context,
    AuthProvider auth,
    OrderProvider orderProvider,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Sign Out',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'Are you sure you want to sign out of the dashboard?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AppTheme.secondaryText),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.rejectedRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await orderProvider.silenceAlarm();
              orderProvider.stopAutoPolling();
              await auth.logout();
            },
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  void _handleAvailabilityToggle(
    BuildContext context,
    bool targetActive,
    OrderProvider orderProvider,
    AuthProvider auth,
  ) {
    if (!targetActive) {
      showDialog(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: AppTheme.rejectedRed),
              SizedBox(width: 8),
              Text(
                'Set Store Inactive?',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ],
          ),
          content: const Text(
            'Closing this store will make it appear Offline to customers on the Dokaan website, and alerts will pause. Existing orders will stay intact.',
            style: TextStyle(fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text(
                'Cancel',
                style: TextStyle(color: AppTheme.secondaryText),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.rejectedRed,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                Navigator.pop(dialogCtx);
                final success = await orderProvider.setSellerActive(false);
                if (success) {
                  auth.updateSelectedStoreStatus(false);
                }
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        success
                            ? 'Seller Inactive (Store Offline)'
                            : 'Failed to update store status on server',
                      ),
                      backgroundColor: success
                          ? AppTheme.rejectedRed
                          : AppTheme.pendingOrange,
                      behavior: SnackBarBehavior.floating,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              },
              child: const Text('Confirm Offline'),
            ),
          ],
        ),
      );
    } else {
      orderProvider.setSellerActive(true).then((success) {
        if (success) {
          auth.updateSelectedStoreStatus(true);
        }
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                success
                    ? 'Seller Active (Store Online & Open)'
                    : 'Failed to update store status on server',
              ),
              backgroundColor: success
                  ? AppTheme.acceptedGreen
                  : AppTheme.pendingOrange,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final orderProvider = Provider.of<OrderProvider>(context);

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.deepPurple,
        elevation: 0,
        titleSpacing: 16,
        toolbarHeight: 68,
        title: InkWell(
          onTap: () => _showStoreSelector(context, auth, orderProvider),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4.0, horizontal: 2.0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // White storefront icon
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.storefront_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              auth.selectedStore?.name ?? 'Dokaan Store',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                letterSpacing: -0.3,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 2),
                          const Icon(
                            Icons.arrow_drop_down,
                            color: Colors.white70,
                            size: 20,
                          ),
                        ],
                      ),
                      Text(
                        auth.currentUser?.name.isNotEmpty == true
                            ? auth.currentUser!.name
                            : (auth.selectedStore != null
                                  ? 'Store ID: ${auth.selectedStore!.id}'
                                  : 'Vendor Portal'),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white70,
                          fontWeight: FontWeight.normal,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'Refresh orders',
            onPressed: () => orderProvider.fetchOrders(),
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded, color: Colors.white),
            tooltip: 'Sign Out',
            onPressed: () => _showLogoutDialog(context, auth, orderProvider),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          // 3. Live Connection Section - Clean white sync bar
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 9.0,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                bottom: BorderSide(color: AppTheme.borderLight, width: 1),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: orderProvider.errorMessage == null
                        ? const Color(0xFF2E7D32)
                        : AppTheme.rejectedRed,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  orderProvider.errorMessage == null
                      ? 'Live Connected'
                      : 'Connection Error',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: orderProvider.errorMessage == null
                        ? const Color(0xFF2E7D32)
                        : AppTheme.rejectedRed,
                  ),
                ),
                const SizedBox(width: 14),
                // Subtle vertical divider
                Container(height: 12, width: 1, color: AppTheme.borderLight),
                const Spacer(),
                const Icon(
                  Icons.access_time_rounded,
                  size: 14,
                  color: AppTheme.secondaryText,
                ),
                const SizedBox(width: 5),
                Text(
                  orderProvider.lastSyncTime != null
                      ? 'Synced: ${DateFormat('hh:mm:ss a').format(orderProvider.lastSyncTime!)}'
                      : 'Connecting...',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryText,
                  ),
                ),
              ],
            ),
          ),

          // 4. Seller Active / Inactive Card - Light lavender background with purple border & accents
          _buildSellerAvailabilityCard(context, orderProvider, auth),

          // Active Continuous Sound Banner (60s timer)
          if (orderProvider.isRinging)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.pendingOrange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppTheme.pendingOrange.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.notifications_active_rounded,
                    color: AppTheme.pendingOrange,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'NEW ORDER ALERT RINGING',
                          style: TextStyle(
                            color: AppTheme.pendingOrange,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          'Auto-stops in ${orderProvider.remainingRingSeconds}s | Unanswered orders stay Pending',
                          style: const TextStyle(
                            color: AppTheme.secondaryText,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.pendingOrange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      elevation: 0,
                    ),
                    child: const Text(
                      'Silence Sound',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    onPressed: () => orderProvider.silenceAlarm(),
                  ),
                ],
              ),
            ),

          // 5. 2x2 Grid Category Dashboard Cards + 6. Completed Orders Card
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 10.0,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    _buildOrderSummaryCard(
                      title: 'Pending',
                      count: orderProvider.pendingOrders.length,
                      icon: Icons.hourglass_top_rounded,
                      accentColor: AppTheme.pendingOrange,
                      bgColor: AppTheme.pendingBg,
                      isSelected: orderProvider.currentTabIndex == 0,
                      onTap: () => orderProvider.setTabIndex(0),
                    ),
                    const SizedBox(width: 12),
                    _buildOrderSummaryCard(
                      title: 'Accepted',
                      count: orderProvider.acceptedOrders.length,
                      icon: Icons.check_circle_rounded,
                      accentColor: AppTheme.acceptedGreen,
                      bgColor: AppTheme.acceptedBg,
                      isSelected: orderProvider.currentTabIndex == 1,
                      onTap: () => orderProvider.setTabIndex(1),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _buildOrderSummaryCard(
                      title: 'Ongoing',
                      count: orderProvider.ongoingOrders.length,
                      icon: Icons.delivery_dining_rounded,
                      accentColor: AppTheme.ongoingBlue,
                      bgColor: AppTheme.ongoingBg,
                      isSelected: orderProvider.currentTabIndex == 2,
                      onTap: () => orderProvider.setTabIndex(2),
                    ),
                    const SizedBox(width: 12),
                    _buildOrderSummaryCard(
                      title: 'Rejected',
                      count: orderProvider.rejectedOrders.length,
                      icon: Icons.cancel_rounded,
                      accentColor: AppTheme.rejectedRed,
                      bgColor: AppTheme.rejectedBg,
                      isSelected: orderProvider.currentTabIndex == 3,
                      onTap: () => orderProvider.setTabIndex(3),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Full-width Completed Orders Card with Deep Purple Gradient
                _buildCompletedOrdersCard(
                  count: orderProvider.completedOrders.length,
                  isSelected: orderProvider.currentTabIndex == 4,
                  onTap: () => orderProvider.setTabIndex(4),
                ),
              ],
            ),
          ),

          // 7. Order List Section Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 4.0, 16.0, 6.0),
            child: Row(
              children: [
                Text(
                  _getCategoryTitle(orderProvider.currentTabIndex),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.deepPurple,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.lightLavender,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.borderLight),
                  ),
                  child: Text(
                    '${orderProvider.currentTabOrderGroups.length} orders (${orderProvider.currentTabOrders.length} items)',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryPurple,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Orders List View
          Expanded(
            child: orderProvider.isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: AppTheme.primaryPurple,
                    ),
                  )
                : orderProvider.errorMessage != null &&
                      orderProvider.currentTabOrderGroups.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.cloud_off_rounded,
                            size: 52,
                            color: AppTheme.textMuted,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            orderProvider.errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppTheme.secondaryText,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.refresh, size: 18),
                            label: const Text('Try Again'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primaryPurple,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => orderProvider.fetchOrders(),
                          ),
                        ],
                      ),
                    ),
                  )
                : orderProvider.currentTabOrderGroups.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppTheme.lightLavender,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              _getEmptyIcon(orderProvider.currentTabIndex),
                              size: 40,
                              color: AppTheme.primaryPurple.withValues(
                                alpha: 0.6,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _getEmptyMessage(orderProvider.currentTabIndex),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryText,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Real-time updates arrive via background polling & notifications',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.secondaryText,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    color: AppTheme.primaryPurple,
                    onRefresh: () => orderProvider.fetchOrders(),
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16.0,
                        vertical: 4.0,
                      ),
                      itemCount: orderProvider.currentTabOrderGroups.length,
                      itemBuilder: (context, index) {
                        final orderGroup =
                            orderProvider.currentTabOrderGroups[index];
                        return _buildOrderGroupCard(
                          context,
                          orderProvider,
                          orderGroup,
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // 4. Seller Active / Inactive Card with subtle decorative curved corner
  Widget _buildSellerAvailabilityCard(
    BuildContext context,
    OrderProvider orderProvider,
    AuthProvider auth,
  ) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                color: AppTheme.lightLavender,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppTheme.primaryPurple.withValues(alpha: 0.22),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primaryPurple.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  // Circular power icon container
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.primaryPurple.withValues(alpha: 0.08),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.power_settings_new_rounded,
                      color: orderProvider.isSellerActive
                          ? AppTheme.acceptedGreen
                          : AppTheme.rejectedRed,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Availability text
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: orderProvider.isSellerActive
                                    ? AppTheme.acceptedGreen
                                    : AppTheme.rejectedRed,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              orderProvider.isSellerActive
                                  ? 'Seller Active (Online)'
                                  : 'Seller Inactive (Offline)',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: orderProvider.isSellerActive
                                    ? const Color(0xFF1B5E20)
                                    : AppTheme.rejectedRed,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          orderProvider.isSellerActive
                              ? 'Store open on customer site & alerts active'
                              : 'Store closed to new orders & alerts paused',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Premium purple toggle switch
                  orderProvider.isUpdatingStatus
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppTheme.primaryPurple,
                          ),
                        )
                      : Switch(
                          value: orderProvider.isSellerActive,
                          activeThumbColor: AppTheme.primaryPurple,
                          activeTrackColor: AppTheme.primaryPurple.withValues(
                            alpha: 0.35,
                          ),
                          inactiveThumbColor: AppTheme.rejectedRed,
                          inactiveTrackColor: AppTheme.rejectedRed.withValues(
                            alpha: 0.25,
                          ),
                          onChanged: (newVal) => _handleAvailabilityToggle(
                            context,
                            newVal,
                            orderProvider,
                            auth,
                          ),
                        ),
                ],
              ),
            ),
            // Decorative subtle curved corner accent (bottom-right)
            Positioned(
              right: -14,
              bottom: -14,
              child: IgnorePointer(
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryPurple.withValues(alpha: 0.05),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getCategoryTitle(int index) {
    switch (index) {
      case 0:
        return 'Pending Orders';
      case 1:
        return 'Accepted Orders';
      case 2:
        return 'Ongoing Orders';
      case 3:
        return 'Rejected Orders';
      case 4:
        return 'Completed Orders';
      default:
        return 'All Orders';
    }
  }

  String _getEmptyMessage(int index) {
    switch (index) {
      case 0:
        return 'No pending orders waiting';
      case 1:
        return 'No accepted orders';
      case 2:
        return 'No orders in progress';
      case 3:
        return 'No rejected orders';
      case 4:
        return 'No completed orders yet';
      default:
        return 'No orders found';
    }
  }

  IconData _getEmptyIcon(int index) {
    switch (index) {
      case 0:
        return Icons.hourglass_empty_rounded;
      case 1:
        return Icons.check_circle_outline_rounded;
      case 2:
        return Icons.delivery_dining_outlined;
      case 3:
        return Icons.cancel_outlined;
      case 4:
        return Icons.task_alt_rounded;
      default:
        return Icons.inbox_outlined;
    }
  }

  // 5. Order Summary Card matching reference image (pastel bg, corner accent, large bold numbers)
  Widget _buildOrderSummaryCard({
    required String title,
    required int count,
    required IconData icon,
    required Color accentColor,
    required Color bgColor,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(
                  vertical: 16,
                  horizontal: 14,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? accentColor : bgColor,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected
                        ? accentColor
                        : accentColor.withValues(alpha: 0.28),
                    width: isSelected ? 2 : 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isSelected
                          ? accentColor.withValues(alpha: 0.25)
                          : Colors.black.withValues(alpha: 0.03),
                      blurRadius: isSelected ? 8 : 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    // Icon container
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Colors.white.withValues(alpha: 0.22)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: isSelected
                            ? null
                            : [
                                BoxShadow(
                                  color: accentColor.withValues(alpha: 0.12),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                      ),
                      child: Icon(
                        icon,
                        color: isSelected ? Colors.white : accentColor,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$count',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: isSelected
                                  ? Colors.white
                                  : AppTheme.primaryText,
                              letterSpacing: -0.5,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isSelected
                                  ? Colors.white.withValues(alpha: 0.95)
                                  : AppTheme.secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Subtle curved decorative corner accent (bottom-right)
              Positioned(
                right: -12,
                bottom: -12,
                child: IgnorePointer(
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Colors.white.withValues(alpha: 0.15)
                          : accentColor.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 6. Completed Orders Card - Deep Purple Gradient with package icon, count badge & chevron
  Widget _buildCompletedOrdersCard({
    required int count,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppTheme.deepPurple, AppTheme.primaryPurple],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isSelected
                      ? Colors.white
                      : AppTheme.secondaryPurple.withValues(alpha: 0.5),
                  width: isSelected ? 2 : 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.deepPurple.withValues(alpha: 0.28),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                children: [
                  // White completed package icon in container
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.inventory_2_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Completed Orders',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Successfully delivered & fulfilled customer orders',
                          style: TextStyle(fontSize: 11, color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  // White rounded count container with purple text
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Text(
                      '$count',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryPurple,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Right-facing chevron
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.white70,
                    size: 22,
                  ),
                ],
              ),
            ),
            // Decorative curved accent
            Positioned(
              right: -16,
              bottom: -16,
              child: IgnorePointer(
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 8. Order Group Details Card displaying ALL products belonging to this order
  Widget _buildOrderGroupCard(
    BuildContext context,
    OrderProvider provider,
    OrderGroupModel orderGroup,
  ) {
    final statusColor = _getStatusColor(orderGroup.status);
    final hasPendingItems = orderGroup.items.any((i) => i.isPending);
    final canPrepareItems = orderGroup.items.any((i) => i.canPrepare);

    return Card(
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: hasPendingItems
              ? AppTheme.pendingOrange.withValues(alpha: 0.5)
              : AppTheme.borderLight,
          width: hasPendingItems ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Order ID & Status Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      'Order #${orderGroup.orderId}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: AppTheme.primaryText,
                      ),
                    ),
                    if (orderGroup.createdAt != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        DateFormat('hh:mm a').format(orderGroup.createdAt!),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    _formatStatusLabel(orderGroup.status),
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 20, color: AppTheme.dividerColor),

            // Store Name & Buyer Info
            Row(
              children: [
                const Icon(
                  Icons.storefront_outlined,
                  size: 16,
                  color: AppTheme.primaryPurple,
                ),
                const SizedBox(width: 6),
                Text(
                  orderGroup.storeName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: AppTheme.primaryText,
                  ),
                ),
                const Spacer(),
                const Icon(
                  Icons.person_outline,
                  size: 16,
                  color: AppTheme.secondaryText,
                ),
                const SizedBox(width: 4),
                Text(
                  orderGroup.buyerName,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.primaryText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // List of ALL Ordered Products belonging to this order
            Container(
              decoration: BoxDecoration(
                color: AppTheme.surfaceMuted,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderLight),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                  vertical: 8,
                  horizontal: 12,
                ),
                itemCount: orderGroup.items.length,
                separatorBuilder: (ctx, idx) =>
                    const Divider(height: 14, color: AppTheme.dividerColor),
                itemBuilder: (ctx, idx) {
                  final item = orderGroup.items[idx];
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppTheme.borderLight),
                        ),
                        child: const Icon(
                          Icons.inventory_2_outlined,
                          size: 16,
                          color: AppTheme.primaryPurple,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${item.quantity}x ${item.productTitle}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: AppTheme.primaryText,
                              ),
                            ),
                            if (item.variantTitle != null &&
                                item.variantTitle!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2.0),
                                child: Text(
                                  'Variant: ${item.variantTitle}',
                                  style: const TextStyle(
                                    color: AppTheme.secondaryText,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.only(top: 2.0),
                              child: Text(
                                'Unit: ${item.formattedUnitPrice} • Item Total: ${item.formattedSubtotal}',
                                style: const TextStyle(
                                  color: AppTheme.secondaryText,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Individual Item Status badge if mixed statuses occur
                      if (orderGroup.items.length > 1) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _getStatusColor(
                              item.status,
                            ).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            _formatStatusLabel(item.status),
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: _getStatusColor(item.status),
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),

            const SizedBox(height: 12),

            // Timestamps: Created Date and Completed Date (for completed orders)
            if (orderGroup.createdAt != null || orderGroup.updatedAt != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: Row(
                  children: [
                    if (orderGroup.createdAt != null) ...[
                      const Icon(
                        Icons.calendar_today_outlined,
                        size: 13,
                        color: AppTheme.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Date: ${DateFormat('dd MMM yyyy, hh:mm a').format(orderGroup.createdAt!)}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                    if (orderGroup.isCompleted &&
                        orderGroup.updatedAt != null) ...[
                      const Spacer(),
                      const Icon(
                        Icons.done_all_rounded,
                        size: 13,
                        color: AppTheme.acceptedGreen,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Delivered: ${DateFormat('dd MMM, hh:mm a').format(orderGroup.updatedAt!)}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.acceptedGreen,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

            // Subtotal / Total Amount Container & Payment Details
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: AppTheme.lightLavender,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderLight),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Total: ${orderGroup.formattedTotalAmount}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryPurple,
                        ),
                      ),
                      Text(
                        '${orderGroup.items.length} product(s) • ${orderGroup.totalItemCount} total items',
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppTheme.secondaryText,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const Icon(
                        Icons.payment_rounded,
                        size: 14,
                        color: AppTheme.secondaryText,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Payment: ${orderGroup.paymentMethod}',
                        style: const TextStyle(
                          color: AppTheme.secondaryText,
                          fontSize: 12,
                        ),
                      ),
                      if (orderGroup.paymentStatus != null &&
                          orderGroup.paymentStatus!.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color:
                                (orderGroup.paymentStatus?.toLowerCase() ==
                                    'paid')
                                ? AppTheme.acceptedGreen.withValues(alpha: 0.12)
                                : AppTheme.pendingOrange.withValues(
                                    alpha: 0.12,
                                  ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            orderGroup.paymentStatus!.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color:
                                  (orderGroup.paymentStatus?.toLowerCase() ==
                                      'paid')
                                  ? AppTheme.acceptedGreen
                                  : AppTheme.pendingOrange,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),

            // Action Buttons for Pending or Awaiting Preparation Orders
            if (hasPendingItems) ...[
              const Divider(height: 22, color: AppTheme.dividerColor),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.rejectedRed,
                        side: const BorderSide(color: AppTheme.rejectedRed),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () =>
                          _confirmRejectGroup(context, provider, orderGroup),
                      child: const Text(
                        'Reject Order',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryPurple,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () =>
                          _confirmAcceptGroup(context, provider, orderGroup),
                      child: const Text(
                        'Accept Order',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ] else if (canPrepareItems) ...[
              const Divider(height: 22, color: AppTheme.dividerColor),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.outdoor_grill_outlined, size: 18),
                  label: const Text('Mark as Preparing / Ongoing'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.ongoingBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () =>
                      _markGroupPreparing(context, provider, orderGroup),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _confirmAcceptGroup(
    BuildContext context,
    OrderProvider provider,
    OrderGroupModel orderGroup,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Accept Order',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Accept Order #${orderGroup.orderId} containing ${orderGroup.items.length} item(s)?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AppTheme.secondaryText),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryPurple,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              final messenger = ScaffoldMessenger.of(context);
              var allAccepted = true;
              for (final item in orderGroup.items.where((i) => i.isPending)) {
                allAccepted =
                    await provider.acceptOrderItem(item.orderItemId) &&
                    allAccepted;
              }
              if (mounted) {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      allAccepted
                          ? 'Order accepted successfully!'
                          : 'Some items could not be accepted. Please retry.',
                    ),
                  ),
                );
              }
            },
            child: const Text('Confirm Accept'),
          ),
        ],
      ),
    );
  }

  void _confirmRejectGroup(
    BuildContext context,
    OrderProvider provider,
    OrderGroupModel orderGroup,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Reject Order',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Reject Order #${orderGroup.orderId} containing ${orderGroup.items.length} item(s)? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AppTheme.secondaryText),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.rejectedRed,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              final messenger = ScaffoldMessenger.of(context);
              var allRejected = true;
              for (final item in orderGroup.items.where((i) => i.isPending)) {
                allRejected =
                    await provider.rejectOrderItem(item.orderItemId) &&
                    allRejected;
              }
              if (mounted) {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      allRejected
                          ? 'Order rejected.'
                          : 'Some items could not be rejected. Please retry.',
                    ),
                  ),
                );
              }
            },
            child: const Text('Confirm Reject'),
          ),
        ],
      ),
    );
  }

  void _markGroupPreparing(
    BuildContext context,
    OrderProvider provider,
    OrderGroupModel orderGroup,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    for (final item in orderGroup.items.where((i) => i.canPrepare)) {
      await provider.markItemPreparing(item.orderItemId);
    }
    if (mounted) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Order moved to Ongoing!')),
      );
    }
  }

  String _formatStatusLabel(String? status) {
    switch (status?.toLowerCase()) {
      case 'awaiting_store_response':
      case 'pending':
        return 'PENDING';
      case 'accepted':
      case 'accepted_by_seller':
        return 'ACCEPTED';
      case 'preparing':
        return 'PREPARING';
      case 'ready_for_pickup':
        return 'READY FOR PICKUP';
      case 'collected':
        return 'COLLECTED';
      case 'out_for_delivery':
        return 'OUT FOR DELIVERY';
      case 'delivered':
      case 'completed':
        return 'DELIVERED / COMPLETED';
      case 'rejected':
      case 'rejected_by_seller':
        return 'REJECTED';
      case 'cancelled':
        return 'CANCELLED';
      default:
        return status?.toUpperCase() ?? 'UNKNOWN';
    }
  }

  Color _getStatusColor(String? status) {
    switch (status?.toLowerCase()) {
      case 'accepted':
      case 'accepted_by_seller':
        return AppTheme.acceptedGreen;
      case 'rejected':
      case 'rejected_by_seller':
      case 'cancelled':
      case 'failed':
        return AppTheme.rejectedRed;
      case 'preparing':
      case 'ready_for_pickup':
      case 'collected':
      case 'out_for_delivery':
        return AppTheme.ongoingBlue;
      case 'delivered':
      case 'completed':
        return AppTheme.acceptedGreen;
      case 'awaiting_store_response':
      case 'pending':
      default:
        return AppTheme.pendingOrange;
    }
  }
}
