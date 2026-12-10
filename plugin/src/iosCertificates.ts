import { X509Certificate } from 'crypto';

export interface IosCertificatesProps {
  iosCertificates?: string[];
}

function parseCertificate(certificate: string): X509Certificate {
  const source = certificate.includes('-----BEGIN CERTIFICATE-----')
    ? Buffer.from(certificate)
    : Buffer.from(certificate.replace(/\s+/g, ''), 'base64');
  try {
    return new X509Certificate(source);
  } catch {
    throw new Error(
      'react-native-mparticle iosCertificates entries must be PEM or base64 DER certificates'
    );
  }
}

export function getIosCertificates(props: IosCertificatesProps): string[] {
  return (props.iosCertificates ?? []).map(certificate =>
    parseCertificate(certificate).raw.toString('base64')
  );
}
