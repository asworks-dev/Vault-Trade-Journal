/**
 * Vault Trade Journal — local-first trading journal.
 * Copyright (c) 2026 AS Works.
 * Licensed under the GNU General Public License v3.0 only. See LICENSE.
 * Made by AS Works.
 */
import { useCallback, useEffect, useRef, useState, type ChangeEvent } from 'react';
import { Camera, CameraOff, Loader2, Upload } from 'lucide-react';
import { decodeQrFile, decodeQrFrame } from '../services/qr';

interface QrScannerProps {
  /** Return false to keep scanning after a rejected code. */
  onResult: (text: string) => Promise<boolean | void> | boolean | void;
  onError?: (message: string) => void;
}

type CameraState = 'starting' | 'live' | 'denied' | 'missing' | 'busy' | 'unavailable';

function cameraMessage(state: CameraState): string {
  switch (state) {
    case 'denied':
      return 'Camera permission was denied. Allow the camera or upload a QR image instead.';
    case 'missing':
      return 'No camera was found. Upload a QR image instead.';
    case 'busy':
      return 'The camera is in use by another app. Close it or upload a QR image instead.';
    case 'unavailable':
      return 'The camera is not available here. Upload a QR image instead.';
    default:
      return '';
  }
}

function cameraErrorState(error: unknown): CameraState {
  const name = error instanceof Error ? error.name : '';
  if (name === 'NotAllowedError' || name === 'SecurityError') return 'denied';
  if (name === 'NotFoundError' || name === 'OverconstrainedError') return 'missing';
  if (name === 'NotReadableError' || name === 'AbortError') return 'busy';
  return 'unavailable';
}

/**
 * In-app QR scanner. Uses the camera when available and always offers an
 * image upload fallback (a screenshot of the QR) for devices without one.
 */
export function QrScanner({ onResult, onError }: QrScannerProps) {
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const streamRef = useRef<MediaStream | null>(null);
  const scanTimer = useRef<number | null>(null);
  const lockedRef = useRef(false);
  const mountedRef = useRef(true);
  const onResultRef = useRef(onResult);
  onResultRef.current = onResult;

  const [cameraState, setCameraState] = useState<CameraState>('starting');
  const [uploadError, setUploadError] = useState<string | null>(null);
  const [decodingFile, setDecodingFile] = useState(false);

  const stopCamera = useCallback(() => {
    if (scanTimer.current !== null) {
      window.clearInterval(scanTimer.current);
      scanTimer.current = null;
    }
    const stream = streamRef.current;
    streamRef.current = null;
    if (stream) {
      for (const track of stream.getTracks()) track.stop();
    }
    const video = videoRef.current;
    if (video) {
      video.pause();
      video.srcObject = null;
    }
  }, []);

  const submitCode = useCallback((text: string) => {
    if (lockedRef.current) return;
    lockedRef.current = true;
    Promise.resolve(onResultRef.current(text))
      .then((accepted) => {
        if (accepted !== false) return;
        // Let the user try again after a short pause so the same frame does
        // not immediately fire the same rejected code again.
        window.setTimeout(() => {
          lockedRef.current = false;
        }, 1000);
      })
      .catch(() => {
        window.setTimeout(() => {
          lockedRef.current = false;
        }, 1000);
      });
  }, []);

  const startCamera = useCallback(async () => {
    stopCamera();
    setCameraState('starting');
    lockedRef.current = false;
    if (!navigator.mediaDevices?.getUserMedia) {
      setCameraState('unavailable');
      return;
    }
    try {
      const stream = await navigator.mediaDevices.getUserMedia({
        audio: false,
        video: { facingMode: { ideal: 'environment' }, width: { ideal: 1280 }, height: { ideal: 720 } },
      });
      if (!mountedRef.current) {
        for (const track of stream.getTracks()) track.stop();
        return;
      }
      streamRef.current = stream;
      const video = videoRef.current;
      if (!video) {
        stopCamera();
        return;
      }
      video.srcObject = stream;
      video.muted = true;
      video.playsInline = true;
      await video.play().catch(() => undefined);
      if (!mountedRef.current) return;
      setCameraState('live');
      if (scanTimer.current !== null) window.clearInterval(scanTimer.current);
      scanTimer.current = window.setInterval(() => {
        if (lockedRef.current) return;
        const frame = videoRef.current;
        if (!frame || frame.readyState < 2) return;
        const found = decodeQrFrame(frame);
        if (found) submitCode(found);
      }, 220);
    } catch (error) {
      if (!mountedRef.current) return;
      const next = cameraErrorState(error);
      setCameraState(next);
      onError?.(cameraMessage(next));
    }
  }, [onError, stopCamera, submitCode]);

  useEffect(() => {
    mountedRef.current = true;
    void startCamera();
    return () => {
      mountedRef.current = false;
      stopCamera();
    };
  }, [startCamera, stopCamera]);

  const handleUpload = async (event: ChangeEvent<HTMLInputElement>) => {
    const file = event.target.files?.[0];
    event.target.value = '';
    if (!file) return;
    setUploadError(null);
    setDecodingFile(true);
    try {
      const text = await decodeQrFile(file);
      if (!text) {
        setUploadError('No QR code was found in that image. Use a sharp screenshot of the QR.');
        return;
      }
      lockedRef.current = false;
      submitCode(text);
    } catch (error) {
      setUploadError(error instanceof Error ? error.message : 'That image could not be read.');
    } finally {
      setDecodingFile(false);
    }
  };

  const cameraProblem = cameraState !== 'live' && cameraState !== 'starting' ? cameraMessage(cameraState) : '';

  return (
    <div className="qr-scanner">
      <div className="qr-video-wrap">
        <video
          ref={videoRef}
          className={`qr-video${cameraState === 'live' ? ' is-live' : ''}`}
          aria-label="Camera preview for scanning a sync QR code"
        />
        {cameraState === 'live' ? <span className="qr-frame" aria-hidden="true" /> : null}
        {cameraState === 'starting' ? (
          <div className="qr-video-placeholder">
            <Loader2 className="spin" size={20} />
            <span>Starting the camera…</span>
          </div>
        ) : null}
        {cameraProblem ? (
          <div className="qr-video-placeholder">
            <CameraOff size={20} />
            <span>{cameraProblem}</span>
          </div>
        ) : null}
      </div>

      <div className="qr-scanner-actions">
        <label className="btn btn-secondary btn-sm qr-upload">
          {decodingFile ? <Loader2 className="spin" size={13} /> : <Upload size={13} />}
          Upload QR image
          <input
            type="file"
            accept="image/png,image/jpeg,image/webp"
            onChange={(event) => void handleUpload(event)}
            disabled={decodingFile}
          />
        </label>
        {cameraState === 'live' || cameraState === 'starting' ? (
          <button
            type="button"
            className="btn btn-ghost btn-sm"
            onClick={() => {
              stopCamera();
              setCameraState('unavailable');
            }}
          >
            <CameraOff size={13} /> Stop camera
          </button>
        ) : (
          <button type="button" className="btn btn-ghost btn-sm" onClick={() => void startCamera()}>
            <Camera size={13} /> Use camera
          </button>
        )}
      </div>
      {uploadError ? (
        <p className="sync-error-text" role="alert">
          {uploadError}
        </p>
      ) : null}
      <p className="sync-hint">
        Hold the QR inside the frame, or upload a saved screenshot of it. Only Vault Trade invite
        codes are accepted.
      </p>
    </div>
  );
}
