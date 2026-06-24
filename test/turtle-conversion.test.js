/**
 * Unit tests for JSON-LD -> Turtle conversion (src/rdf/turtle.js).
 *
 * Regression tests for two data-loss bugs in the conneg conversion:
 *   A. Nested blank nodes (anonymous objects, e.g. a schema:QuantitativeValue)
 *      were dropped entirely from the Turtle output — both the predicate
 *      pointing at them and their own triples vanished.
 *   B. Compact-IRI object references (`{"@id":"prefix:suffix"}`) were emitted
 *      unexpanded as bogus absolute IRIs (`<health:bodyWeight>`) instead of
 *      being expanded against the document @context.
 */
import { describe, it } from 'node:test';
import assert from 'node:assert';
import { jsonLdToTurtle } from '../src/rdf/turtle.js';

const BASE = 'https://pod.example/r';

describe('jsonLdToTurtle', () => {
  it('emits a nested blank node and its triples (does not drop them)', async () => {
    const doc = {
      '@context': { schema: 'https://schema.org/' },
      '@id': BASE,
      'https://example.org/result': {
        '@type': 'schema:QuantitativeValue',
        'schema:value': 85.6,
        'schema:unitCode': 'kg'
      }
    };

    const ttl = await jsonLdToTurtle(doc, BASE);

    assert.match(ttl, /example\.org\/result/, 'predicate to the nested node must be present');
    assert.match(ttl, /QuantitativeValue/, 'nested node type must be present');
    assert.match(ttl, /85\.6/, 'the measured value must be present');
    assert.match(ttl, /"kg"/, 'the unit must be present');
  });

  it('expands a compact-IRI object reference against the context', async () => {
    const doc = {
      '@context': { health: 'https://pod.example/vocab/health#' },
      '@id': BASE,
      'https://example.org/prop': { '@id': 'health:bodyWeight' }
    };

    const ttl = await jsonLdToTurtle(doc, BASE);

    // With document-context prefixes now passing through to the writer, the
    // object is emitted as the prefixed name `health:bodyWeight` under a
    // declared `@prefix health:` rather than a full <IRI>. Both are valid and
    // equivalent — assert resolution via a round-trip parse (robust to either
    // serialization), and that the old bogus relative-IRI form never appears.
    const { Parser } = await import('n3');
    const quads = new Parser({ baseIRI: BASE }).parse(ttl);
    const objQuad = quads.find(q => q.predicate.value === 'https://example.org/prop');
    assert.ok(objQuad, 'the prop triple must be present');
    assert.strictEqual(objQuad.object.value, 'https://pod.example/vocab/health#bodyWeight',
      'compact IRI must resolve to the full IRI');
    assert.doesNotMatch(ttl, /<health:bodyWeight>/,
      'must not emit the unexpanded compact IRI as a bogus absolute IRI');
  });
});
