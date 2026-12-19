// Software RayQuery polyfill for hosts without D3D12_RAYTRACING_TIER_1_1 (GTX 16xx).
// Activated with -DLARP_SW_RT=1 -FI shaders/replace/sw_rayquery.hlsli
//
// Layout contracts (must match the SW BVH writer in crates/larp-gpu/src/rt.rs):
//
// TLAS ByteAddressBuffer:
//   [0..16)  uint4 header = { node_count, instance_count, nodes_byte_off, inst_byte_off }
//   nodes: BVH2 node x node_count
//     +0  float3 bmin;  uint left_or_leaf;   // bit31=leaf, leaf: (count<<24)|first_prim
//     +16 float3 bmax;  uint right_or_pad;
//   instances: 128-byte records x instance_count
//     +0   float3x4 inv_transform (row-major, 48 bytes)
//     +48  float3x4 obj_to_world  (row-major, 48 bytes)
//     +96  uint id_and_mask;          // 0..23 InstanceID, 24..31 Mask
//     +100 uint contrib_and_flags;    // 0..23 Contrib, 24..31 instance flags
//     +104 uint2 blas_desc;           // unused by traverser / reserved
//     +112 uint  blas_byte_off;       // byte offset of BLAS in same buffer (or separate pool)
//     +116 uint  pad;
//
// BLAS (at blas_byte_off):
//   [0..16) uint4 header = { node_count, prim_count, nodes_off, prims_off }
//   nodes: same BVH2 node layout
//   prims: 48-byte records
//     +0  uint geom_and_opaque; // bit0=opaque, bits8..31 geometry_index
//     +4  uint prim_index;
//     +8  float3 v0, v1, v2;

#ifdef LARP_SW_RT

#ifndef RAY_FLAG_NONE
#define RAY_FLAG_NONE                             0x0u
#define RAY_FLAG_FORCE_OPAQUE                     0x1u
#define RAY_FLAG_FORCE_NON_OPAQUE                 0x2u
#define RAY_FLAG_ACCEPT_FIRST_HIT_AND_END_SEARCH  0x4u
#define RAY_FLAG_SKIP_CLOSEST_HIT_SHADER          0x8u
#define RAY_FLAG_CULL_BACK_FACING_TRIANGLES       0x10u
#define RAY_FLAG_CULL_FRONT_FACING_TRIANGLES      0x20u
#define RAY_FLAG_CULL_OPAQUE                      0x40u
#define RAY_FLAG_CULL_NON_OPAQUE                  0x80u
#define RAY_FLAG_SKIP_TRIANGLES                   0x100u
#define RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES       0x200u
#endif

#ifndef COMMITTED_NOTHING
#define COMMITTED_NOTHING                   0u
#define COMMITTED_TRIANGLE_HIT              1u
#define COMMITTED_PROCEDURAL_PRIMITIVE_HIT  2u
#define CANDIDATE_NON_OPAQUE_TRIANGLE       0u
#define CANDIDATE_PROCEDURAL_PRIMITIVE      1u
#endif

#define RaytracingAccelerationStructure ByteAddressBuffer

struct SwHit {
    float t;
    float2 bary;
    uint inst_idx;
    uint inst_id;
    uint contrib;
    uint geom;
    uint prim;
    bool front;
    float3x4 o2w;
};

static float3 sw_xform_dir(float3x4 m, float3 v) {
    return float3(dot(m[0].xyz, v), dot(m[1].xyz, v), dot(m[2].xyz, v));
}

static float3 sw_xform_pt(float3x4 m, float3 p) {
    return float3(dot(m[0].xyz, p) + m[0].w,
                  dot(m[1].xyz, p) + m[1].w,
                  dot(m[2].xyz, p) + m[2].w);
}

static bool sw_slab(float3 bmin, float3 bmax, float3 ro, float3 inv_rd,
                    float tmin, float tmax, out float t_near)
{
    float3 t0 = (bmin - ro) * inv_rd;
    float3 t1 = (bmax - ro) * inv_rd;
    float3 lo = min(t0, t1);
    float3 hi = max(t0, t1);
    t_near = max(max(lo.x, lo.y), max(lo.z, tmin));
    float t_far = min(min(hi.x, hi.y), min(hi.z, tmax));
    return t_near <= t_far;
}

static bool sw_tri(
    float3 v0, float3 v1, float3 v2,
    float3 ro, float3 rd, float tmin, float tmax,
    bool cull_front, bool cull_back,
    out float t, out float2 bary, out bool front)
{
    float3 e1 = v1 - v0;
    float3 e2 = v2 - v0;
    float3 pvec = cross(rd, e2);
    float det = dot(e1, pvec);
    front = det > 0.0f;
    if (abs(det) < 1e-20f) { t = tmax; bary = 0; return false; }
    if ((cull_back && !front) || (cull_front && front)) { t = tmax; bary = 0; return false; }
    float inv_det = rcp(det);
    float3 tvec = ro - v0;
    float u = dot(tvec, pvec) * inv_det;
    if (u < 0.0f || u > 1.0f) { t = tmax; bary = 0; return false; }
    float3 qvec = cross(tvec, e1);
    float v = dot(rd, qvec) * inv_det;
    if (v < 0.0f || (u + v) > 1.0f) { t = tmax; bary = 0; return false; }
    t = dot(e2, qvec) * inv_det;
    bary = float2(u, v);
    return t >= tmin && t < tmax;
}

template<uint ConstFlags>
struct SwRayQuery {
    ByteAddressBuffer tlas;
    uint flags;
    uint mask;
    float3 ro;
    float3 rd;
    float3 inv_rd;
    float tmin;
    float tmax;

    uint committed_status;
    SwHit committed;
    SwHit candidate;

    bool active;
    bool aborted;
    bool has_candidate;

    // TLAS walk
    int tlas_sp;
    uint tlas_stack[48];
    uint cur_tlas_leaf_i;
    uint cur_tlas_leaf_end;
    uint cur_tlas_inst_base;

    // Current instance / BLAS
    bool in_blas;
    uint cur_inst_idx;
    uint cur_inst_id;
    uint cur_contrib;
    uint cur_blas_base;
    float3x4 cur_o2w;
    float3x4 cur_inv;
    float3 obj_ro;
    float3 obj_rd;
    float3 obj_inv_rd;
    bool cur_opaque_default;
    bool cur_cull_disable;
    bool cur_flip_winding;

    int blas_sp;
    uint blas_stack[48];
    uint cur_leaf_i;
    uint cur_leaf_end;
    uint cur_prim_base;

    void TraceRayInline(ByteAddressBuffer accel, uint RayFlags, uint InclusionMask, RayDesc Ray) {
        tlas = accel;
        flags = ConstFlags | RayFlags;
        mask = InclusionMask & 0xFFu;
        ro = Ray.Origin;
        rd = Ray.Direction;
        inv_rd = rcp(rd + float3(rd == 0.0f) * 1e-20f);
        tmin = Ray.TMin;
        tmax = Ray.TMax;
        committed_status = COMMITTED_NOTHING;
        committed.t = Ray.TMax;
        active = true;
        aborted = false;
        has_candidate = false;
        in_blas = false;
        tlas_sp = 0;
        blas_sp = 0;
        cur_leaf_i = 0;
        cur_leaf_end = 0;
        cur_tlas_leaf_i = 0;
        cur_tlas_leaf_end = 0;
        cur_tlas_inst_base = 0;

        uint4 hdr = tlas.Load4(0u);
        if (hdr.x == 0u || hdr.y == 0u || (flags & RAY_FLAG_SKIP_TRIANGLES) != 0u) {
            active = false;
            return;
        }
        cur_tlas_inst_base = hdr.w;
        // Push root node (nodes start at hdr.z)
        tlas_stack[tlas_sp++] = hdr.z; // byte offset of root node
    }

    bool Proceed() {
        if (!active || aborted) return false;

        const bool force_opaque     = (flags & RAY_FLAG_FORCE_OPAQUE) != 0u;
        const bool force_non_opaque = (flags & RAY_FLAG_FORCE_NON_OPAQUE) != 0u;
        const bool accept_first     = (flags & RAY_FLAG_ACCEPT_FIRST_HIT_AND_END_SEARCH) != 0u;
        const bool cull_back        = (flags & RAY_FLAG_CULL_BACK_FACING_TRIANGLES) != 0u;
        const bool cull_front       = (flags & RAY_FLAG_CULL_FRONT_FACING_TRIANGLES) != 0u;
        const bool cull_opaque      = (flags & RAY_FLAG_CULL_OPAQUE) != 0u;
        const bool cull_non_opaque  = (flags & RAY_FLAG_CULL_NON_OPAQUE) != 0u;

        // Resume non-opaque candidate presentation
        if (has_candidate) {
            has_candidate = false;
            // Caller must CommitNonOpaqueTriangleHit() or ignore; continue search
        }

        [loop]
        while (true) {
            // ---- BLAS leaf / node walk ----
            if (in_blas) {
                // Finish pending leaf triangles first
                while (cur_leaf_i < cur_leaf_end) {
                    uint prim_off = cur_prim_base + cur_leaf_i * 48u;
                    cur_leaf_i++;

                    uint geom_and_opaque = tlas.Load(prim_off + 0u);
                    uint prim_index      = tlas.Load(prim_off + 4u);
                    float3 v0 = asfloat(tlas.Load3(prim_off + 8u));
                    float3 v1 = asfloat(tlas.Load3(prim_off + 20u));
                    float3 v2 = asfloat(tlas.Load3(prim_off + 32u));

                    bool prim_opaque = (geom_and_opaque & 1u) != 0u;
                    if (force_opaque) prim_opaque = true;
                    if (force_non_opaque) prim_opaque = false;
                    if (prim_opaque && cull_opaque) continue;
                    if (!prim_opaque && cull_non_opaque) continue;

                    bool cf = cull_front;
                    bool cb = cull_back;
                    if (cur_cull_disable) { cf = false; cb = false; }
                    if (cur_flip_winding) { bool tmp = cf; cf = cb; cb = tmp; }

                    float t; float2 bary; bool front;
                    if (!sw_tri(v0, v1, v2, obj_ro, obj_rd, tmin, tmax, cf, cb, t, bary, front))
                        continue;

                    // World-space t is the same as object-space t for affine transforms
                    // only if direction was transformed without renormalization; we keep
                    // the parametric t from the object ray (consistent with DXR).
                    SwHit hit;
                    hit.t = t;
                    hit.bary = bary;
                    hit.inst_idx = cur_inst_idx;
                    hit.inst_id = cur_inst_id;
                    hit.contrib = cur_contrib;
                    hit.geom = geom_and_opaque >> 8;
                    hit.prim = prim_index;
                    hit.front = front;
                    hit.o2w = cur_o2w;

                    if (prim_opaque) {
                        committed = hit;
                        committed_status = COMMITTED_TRIANGLE_HIT;
                        tmax = t;
                        if (accept_first) {
                            active = false;
                            return false;
                        }
                    } else {
                        candidate = hit;
                        has_candidate = true;
                        return true; // present non-opaque candidate
                    }
                }

                // BLAS internal nodes
                if (blas_sp == 0) {
                    in_blas = false;
                    continue; // back to TLAS
                }

                uint node_off = blas_stack[--blas_sp];
                float3 bmin = asfloat(tlas.Load3(node_off + 0u));
                uint left_or_leaf = tlas.Load(node_off + 12u);
                float3 bmax = asfloat(tlas.Load3(node_off + 16u));
                uint right_or_pad = tlas.Load(node_off + 28u);

                float t_near;
                if (!sw_slab(bmin, bmax, obj_ro, obj_inv_rd, tmin, tmax, t_near))
                    continue;

                if ((left_or_leaf & 0x80000000u) != 0u) {
                    // Leaf
                    uint count = (left_or_leaf >> 24) & 0x7Fu;
                    uint first = left_or_leaf & 0x00FFFFFFu;
                    cur_leaf_i = 0;
                    cur_leaf_end = count;
                    // prims_off is relative to BLAS base; first is prim index
                    // We stored prims immediately after nodes; cur_prim_base set when entering BLAS
                    cur_leaf_i = first;
                    cur_leaf_end = first + count;
                    continue;
                } else {
                    // Internal: push children (near first is optional)
                    if (blas_sp < 46) {
                        blas_stack[blas_sp++] = right_or_pad;
                        blas_stack[blas_sp++] = left_or_leaf;
                    }
                    continue;
                }
            }

            // ---- Pending TLAS leaf instances (resumes after each BLAS completes) ----
            [loop]
            while (cur_tlas_leaf_i < cur_tlas_leaf_end) {
                uint inst_idx = cur_tlas_leaf_i++;
                uint ioff = cur_tlas_inst_base + inst_idx * 128u;

                uint id_and_mask = tlas.Load(ioff + 96u);
                uint inst_mask = (id_and_mask >> 24) & 0xFFu;
                if ((inst_mask & mask) == 0u) continue;

                uint contrib_and_flags = tlas.Load(ioff + 100u);
                uint iflags = (contrib_and_flags >> 24) & 0xFFu;

                // Load transforms
                float4 r0 = asfloat(tlas.Load4(ioff + 0u));
                float4 r1 = asfloat(tlas.Load4(ioff + 16u));
                float4 r2 = asfloat(tlas.Load4(ioff + 32u));
                cur_inv = float3x4(r0, r1, r2);

                float4 o0 = asfloat(tlas.Load4(ioff + 48u));
                float4 o1 = asfloat(tlas.Load4(ioff + 64u));
                float4 o2 = asfloat(tlas.Load4(ioff + 80u));
                cur_o2w = float3x4(o0, o1, o2);

                cur_inst_idx = inst_idx;
                cur_inst_id = id_and_mask & 0x00FFFFFFu;
                cur_contrib = contrib_and_flags & 0x00FFFFFFu;
                cur_opaque_default = (iflags & 0x1u) == 0u;
                cur_cull_disable = (iflags & 0x1u) != 0u;
                cur_flip_winding = (iflags & 0x2u) != 0u;

                uint blas_off = tlas.Load(ioff + 112u);
                cur_blas_base = blas_off;

                // Transform ray into object space
                obj_ro = sw_xform_pt(cur_inv, ro);
                obj_rd = sw_xform_dir(cur_inv, rd);
                obj_inv_rd = rcp(obj_rd + float3(obj_rd == 0.0f) * 1e-20f);

                // Enter BLAS
                uint4 bh = tlas.Load4(blas_off);
                if (bh.x == 0u) continue;
                cur_prim_base = blas_off + bh.w;
                in_blas = true;
                blas_sp = 0;
                cur_leaf_i = 0;
                cur_leaf_end = 0;
                blas_stack[blas_sp++] = blas_off + bh.z;
                break;
            }
            if (in_blas) continue;

            // ---- TLAS walk ----
            if (tlas_sp == 0) {
                active = false;
                return false;
            }

            uint node_off = tlas_stack[--tlas_sp];
            float3 bmin = asfloat(tlas.Load3(node_off + 0u));
            uint left_or_leaf = tlas.Load(node_off + 12u);
            float3 bmax = asfloat(tlas.Load3(node_off + 16u));
            uint right_or_pad = tlas.Load(node_off + 28u);

            float t_near;
            if (!sw_slab(bmin, bmax, ro, inv_rd, tmin, tmax, t_near))
                continue;

            if ((left_or_leaf & 0x80000000u) != 0u) {
                // TLAS leaf -> queue all instances [first .. first + count)
                uint count = (left_or_leaf >> 24) & 0x7Fu;
                uint first = left_or_leaf & 0x00FFFFFFu;
                cur_tlas_leaf_i = first;
                cur_tlas_leaf_end = first + count;
                continue;
            } else {
                // TLAS internal
                if (tlas_sp < 46) {
                    tlas_stack[tlas_sp++] = right_or_pad;
                    tlas_stack[tlas_sp++] = left_or_leaf;
                }
                continue;
            }
        }
        return false;
    }

    void Abort() { aborted = true; active = false; }

    void CommitNonOpaqueTriangleHit() {
        committed = candidate;
        committed_status = COMMITTED_TRIANGLE_HIT;
        tmax = candidate.t;
        has_candidate = false;
        if ((flags & RAY_FLAG_ACCEPT_FIRST_HIT_AND_END_SEARCH) != 0u) Abort();
    }

    uint CommittedStatus() { return committed_status; }
    float CommittedRayT() { return committed.t; }
    float CommittedTriangleRayT() { return committed.t; }
    uint CommittedInstanceID() { return committed.inst_id; }
    uint CommittedInstanceIndex() { return committed.inst_idx; }
    uint CommittedInstanceContributionToHitGroupIndex() { return committed.contrib; }
    uint CommittedGeometryIndex() { return committed.geom; }
    uint CommittedPrimitiveIndex() { return committed.prim; }
    float2 CommittedTriangleBarycentrics() { return committed.bary; }
    bool CommittedTriangleFrontFace() { return committed.front; }
    float3x4 CommittedObjectToWorld3x4() { return committed.o2w; }

    uint CandidateType() { return CANDIDATE_NON_OPAQUE_TRIANGLE; }
    float CandidateRayT() { return candidate.t; }
    // DXR name used by the replacement shaders (same as CandidateRayT for triangles).
    float CandidateTriangleRayT() { return candidate.t; }
    uint CandidateInstanceID() { return candidate.inst_id; }
    uint CandidateInstanceIndex() { return candidate.inst_idx; }
    uint CandidateInstanceContributionToHitGroupIndex() { return candidate.contrib; }
    uint CandidateGeometryIndex() { return candidate.geom; }
    uint CandidatePrimitiveIndex() { return candidate.prim; }
    float2 CandidateTriangleBarycentrics() { return candidate.bary; }
    bool CandidateTriangleFrontFace() { return candidate.front; }
};

#define RayQuery SwRayQuery

#endif // LARP_SW_RT
