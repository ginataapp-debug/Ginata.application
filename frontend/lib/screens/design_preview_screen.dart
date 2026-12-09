import 'package:flutter/material.dart';
import '../theme/ginata_theme.dart';
import '../theme/ginata_ui.dart';

class DesignPreviewScreen extends StatelessWidget {
  const DesignPreviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ginata Design System Preview'),
        actions: [
          IconButton(
            icon: Icon(Theme.of(context).brightness == Brightness.light
                ? Icons.dark_mode
                : Icons.light_mode),
            onPressed: () {
              // This is just a preview, parent should handle theme toggle
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(GinataDesign.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle('Colors & Contrast'),
            const SizedBox(height: GinataDesign.spacingSm),
            Wrap(
              spacing: GinataDesign.spacingSm,
              runSpacing: GinataDesign.spacingSm,
              children: [
                _colorBox('Primary', GinataColors.primaryOf(context)),
                _colorBox('Secondary', GinataColors.secondaryOf(context)),
                _colorBox('Background', GinataColors.backgroundOf(context)),
                _colorBox('Surface', GinataColors.surfaceOf(context)),
                _colorBox('Contrast Text', GinataColors.contrastTextOf(context)),
                _colorBox('Contrast Border', GinataColors.contrastBorderOf(context)),
              ],
            ),
            const SizedBox(height: GinataDesign.spacingLg),
            _sectionTitle('Standardized Buttons'),
            const SizedBox(height: GinataDesign.spacingSm),
            GinataButton(
              label: 'Elevated Primary',
              onPressed: () {},
            ),
            const SizedBox(height: GinataDesign.spacingSm),
            GinataButton(
              label: 'Outlined Secondary',
              onPressed: () {},
              elevated: false,
              outlined: true,
            ),
            const SizedBox(height: GinataDesign.spacingSm),
            GinataButton(
              label: 'Disabled Button',
              onPressed: null,
              disabled: true,
            ),
            const SizedBox(height: GinataDesign.spacingSm),
            Row(
              children: [
                Expanded(
                  child: GinataButton(
                    label: 'Success',
                    onPressed: () {},
                    tone: GStatusTone.success,
                  ),
                ),
                const SizedBox(width: GinataDesign.spacingSm),
                Expanded(
                  child: GinataButton(
                    label: 'Danger',
                    onPressed: () {},
                    tone: GStatusTone.danger,
                  ),
                ),
              ],
            ),
            const SizedBox(height: GinataDesign.spacingLg),
            _sectionTitle('Standardized Inputs'),
            const SizedBox(height: GinataDesign.spacingSm),
            const GinataInput(
              label: 'Full Name',
              hintText: 'Enter your name',
            ),
            const SizedBox(height: GinataDesign.spacingSm),
            const GinataInput(
              label: 'Email Address',
              keyboardType: TextInputType.emailAddress,
              suffixIcon: Icon(Icons.email),
            ),
            const SizedBox(height: GinataDesign.spacingSm),
            const GinataInput(
              label: 'Password',
              obscureText: true,
              suffixIcon: Icon(Icons.visibility),
            ),
            const SizedBox(height: GinataDesign.spacingSm),
            const GinataInput(
              label: 'Disabled Field',
              enabled: false,
              hintText: 'You cannot edit this',
            ),
            const SizedBox(height: GinataDesign.spacingLg),
            _sectionTitle('Depth & Spacing'),
            const SizedBox(height: GinataDesign.spacingSm),
            Container(
              height: 100,
              decoration: BoxDecoration(
                color: GinataColors.surfaceOf(context),
                borderRadius: BorderRadius.circular(8),
                boxShadow: [GinataDesign.shadowMd],
                border: Border.all(color: GinataColors.contrastBorderOf(context), width: 0.5),
              ),
              alignment: Alignment.center,
              child: Text(
                'Shadow MD with Contrast Border',
                style: TextStyle(color: GinataColors.contrastTextOf(context)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Text(
      title.toUpperCase(),
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.2,
        color: GinataColors.textSecondary,
      ),
    );
  }

  Widget _colorBox(String label, Color color) {
    return Column(
      children: [
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey.shade400, width: 0.5),
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 10)),
      ],
    );
  }
}
