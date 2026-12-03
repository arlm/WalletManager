// Load the camera/image decoder only when QR scanning is requested.
const reader = async () => {
  const { BrowserQRCodeReader } = await import('@zxing/browser');
  return new BrowserQRCodeReader();
};

// ZXing's ResultMetadataType.BYTE_SEGMENTS is 2. Use raw byte segments so
// CompactSeedQR entropy is never corrupted by a text decoder (including NULs).
export function qrPayload(result) {
  const segments = result.getResultMetadata()?.get(2);
  if (segments?.length === 1 && [16, 32].includes(segments[0].length)) return Uint8Array.from(segments[0]);
  return result.getText();
}
export async function scanImage(file) {
  if (!file || file.size > 20 * 1024 * 1024) throw new Error('Choose a QR image smaller than 20 MB.');
  const url = URL.createObjectURL(file);
  try { return qrPayload(await (await reader()).decodeFromImageUrl(url)); }
  catch { throw new Error('No readable QR code found. Choose a clear, uncropped QR image.'); }
  finally { URL.revokeObjectURL(url); }
}
export function startCamera(video, onResult, onError) {
  let active = true;
  let stream;
  let controls;
  const stop = () => {
    active = false;
    controls?.stop();
    stream?.getTracks().forEach(track => track.stop());
    video.srcObject = null;
  };
  (async () => {
    try {
      if (!navigator.mediaDevices?.getUserMedia) throw new Error('Camera access requires HTTPS or localhost. You can also choose a QR image.');
      stream = await navigator.mediaDevices.getUserMedia({ audio: false, video: { facingMode: { ideal: 'environment' } } });
      if (!active) { stop(); return; }
      const decoder = await reader();
      if (!active) { stop(); return; }
      controls = await decoder.decodeFromStream(stream, video, result => {
        if (result && active) {
          const payload = qrPayload(result);
          stop(); onResult(payload);
        }
      });
      if (!active) controls.stop();
    } catch (error) {
      if (active) { stop(); onError(error.name === 'NotAllowedError' ? 'Camera permission was denied. Allow camera access or choose a QR image.' : error.message || 'Camera unavailable. Choose a QR image instead.'); }
    }
  })();
  return stop;
}
