import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const String kSupportEmail = 'sumitkarmakar97000@gmail.com';
const String kOfficialSourceUrl = 'https://vbgramgrep.dord.gov.in/';

void showGramSevaLegalDialog(BuildContext context, {int initialTab = 0}) {
  showDialog(
    context: context,
    builder: (ctx) => _LegalInfoDialog(initialTab: initialTab),
  );
}

class LegalDisclaimerBanner extends StatelessWidget {
  final bool compact;

  const LegalDisclaimerBanner({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    const saffronDark = Color(0xFFBF360C);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 12 : 14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 18, color: Colors.orange.shade900),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Independent Private Platform • Not a Government Portal',
                      style: TextStyle(
                        fontSize: compact ? 12 : 12.5,
                        fontWeight: FontWeight.bold,
                        color: saffronDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'GramSeva is a private SaaS productivity & record-management utility developed by Sumit Karmakar. It is NOT affiliated with or endorsed by the Government of India, State Government, MoRD, NIC, or any Panchayat Department.',
                      style: TextStyle(
                        fontSize: compact ? 11.2 : 11.8,
                        color: Colors.grey.shade800,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'সতর্কবার্তা: এটি একটি ব্যক্তিগত সফটওয়্যার টুল, কোনো সরকারি পোর্টাল বা অ্যাপ নয়। ব্যবহারকারীরা নিজ দায়িত্বে অফিসিয়াল Excel/রিপোর্ট থেকে তথ্য পরিচালনা করেন। সরকারি তথ্যের মূল উৎস: $kOfficialSourceUrl',
                      style: TextStyle(
                        fontSize: compact ? 11.2 : 11.8,
                        color: Colors.grey.shade700,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _LegalLinkPill(
                label: 'Disclaimer & Source',
                onTap: () => showGramSevaLegalDialog(context, initialTab: 0),
              ),
              _LegalLinkPill(
                label: 'Privacy Policy',
                onTap: () => showGramSevaLegalDialog(context, initialTab: 1),
              ),
              _LegalLinkPill(
                label: 'Terms & Contact',
                onTap: () => showGramSevaLegalDialog(context, initialTab: 2),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  Clipboard.setData(const ClipboardData(text: kSupportEmail));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Support email copied: $kSupportEmail'),
                    ),
                  );
                },
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.email_outlined,
                          size: 13.5, color: Colors.grey.shade700),
                      const SizedBox(width: 4),
                      Text(
                        kSupportEmail,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Colors.grey.shade800,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegalLinkPill extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _LegalLinkPill({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.orange.shade300),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: Colors.deepOrange.shade900,
          ),
        ),
      ),
    );
  }
}

class _LegalInfoDialog extends StatefulWidget {
  final int initialTab;
  const _LegalInfoDialog({required this.initialTab});

  @override
  State<_LegalInfoDialog> createState() => _LegalInfoDialogState();
}

class _LegalInfoDialogState extends State<_LegalInfoDialog> {
  late int _tab;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 2);
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['Disclaimer & Source', 'Privacy Policy', 'Terms & Contact'];

    return AlertDialog(
      title: Text(titles[_tab]),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Disclaimer')),
                ButtonSegment(value: 1, label: Text('Privacy')),
                ButtonSegment(value: 2, label: Text('Terms / Contact')),
              ],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 340),
              child: SingleChildScrollView(
                child: _tab == 0
                    ? _buildDisclaimerText()
                    : (_tab == 1 ? _buildPrivacyText() : _buildTermsText(context)),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('বন্ধ করুন / Close'),
        ),
      ],
    );
  }

  Widget _buildDisclaimerText() {
    return const SelectableText(
      '1. Non-Government Affiliation Disclaimer:\n'
      'GramSeva is an independent, privately developed Software-as-a-Service (SaaS) productivity and office record-management application created by Sumit Karmakar. It is NOT an official portal or mobile application of the Ministry of Rural Development (MoRD), Government of India, any State Government, NIC, or any Gram Panchayat.\n\n'
      '2. Official Source of Government Information:\n'
      'All statutory schemes, public reports, e-Muster, and job card status registers originate from official government portals such as $kOfficialSourceUrl and https://nrega.nic.in/. Always verify official submissions and statutory decisions directly on government portals.\n\n'
      '3. User-Supplied Data Only:\n'
      'GramSeva does not automatically scrape, bypass, or pull restricted data from government servers. All Excel files, work demands, scheme details, photos, and payment monitoring entries are voluntarily uploaded or entered by authorized office personnel/users.\n\n'
      'বাংলা ঘোষণা:\n'
      'GramSeva সম্পূর্ণ ব্যক্তিগতভাবে তৈরি একটি ডিজিটাল রেকর্ড ও এক্সেল ম্যানেজমেন্ট সহায়তা টুল। এটি কোনো সরকারি ওয়েবসাইট বা সরকারি অ্যাপ নয় এবং কোনো সরকারি দপ্তরের প্রতিনিধিত্ব করে না।',
      style: TextStyle(fontSize: 13, height: 1.45),
    );
  }

  Widget _buildPrivacyText() {
    return const SelectableText(
      'Privacy Policy (Effective 2026):\n\n'
      '1. Information Stored:\n'
      '• Authorized Team Account Info: User ID, display name, role, Panchayat Code, and optional Sansad label created by the workspace administrator.\n'
      '• Operational Work Records: Job card work-demand lists, Excel exports, Scheme entries, optional geo-tagged site photos, Payment FTO copies/numbers, and Muster T+8 tracking summaries uploaded by authorized GP staff.\n'
      '• We do NOT collect or store full Aadhaar numbers, OTPs, or personal bank passwords inside public pages.\n\n'
      '2. Data Isolation & Security:\n'
      'All tenant data is isolated per Panchayat workspace in Google Firebase Firestore and protected by authenticated role-based access rules.\n\n'
      '3. Data Retention & Deletion Rights:\n'
      'Administrators can clear demand batches, status Excel data, payment records, or delete team user IDs directly inside the portal. To request complete workspace or account data deletion, contact $kSupportEmail.',
      style: TextStyle(fontSize: 13, height: 1.45),
    );
  }

  Widget _buildTermsText(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SelectableText(
          'Terms of Use & Support Contact:\n\n'
          '1. Authorized Utility Use Only:\n'
          'This software is provided as an internal administrative productivity utility for organizing spreadsheets, work demand tracking, and report reconciliation. Users are solely responsible for the accuracy and lawful authorization of the files and entries they upload.\n\n'
          '2. No Misrepresentation:\n'
          'Users must not misrepresent reports exported from this tool as official government certificates without verifying and processing them through official government portals.\n\n'
          '3. Service Availability ("As-Is"):\n'
          'While reasonable care is taken to maintain accuracy and uptime, the developer is not liable for administrative delays, third-party portal changes, or user data-entry errors.\n\n'
          '4. Developer / Grievance Support Contact:\n'
          'Name: Sumit Karmakar\n'
          'Support Email: $kSupportEmail',
          style: TextStyle(fontSize: 13, height: 1.45),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () {
            Clipboard.setData(const ClipboardData(text: kSupportEmail));
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Copied: $kSupportEmail')),
            );
          },
          icon: const Icon(Icons.copy, size: 16),
          label: const Text('Copy Support Email'),
        ),
      ],
    );
  }
}
