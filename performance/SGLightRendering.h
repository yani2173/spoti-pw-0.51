#import <Foundation/Foundation.h>

// Main-thread policy for verified 1.3.0 decorative renderers, separate from audio playback.
// interactionBusy covers player transitions OR UIKit scroll/drag tracking.
void SGInstallLightRendering(BOOL lightMode, BOOL inactive, BOOL interactionBusy);
void SGApplyLightRendering(BOOL lightMode, BOOL inactive, BOOL interactionBusy);
// YES for the shader around the tab bar and mini player, which interactionBusy leaves running.
BOOL SGVisualizerDrawsBar(id view);
