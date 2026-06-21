---
name: lgm-extraction-template
description: Extract structured metadata from a large genomic model paper using a strict no-inference schema. Use when reviewing LGM papers or related foundation-model literature and the output needs exact fields, benchmark numbers, and training details.
group: literature-extraction
---

Parse the attached paper and package the information using the schema below. Follow these rules:
- Every field must be addressed. If the paper does not report something, write `"Not reported"`.
- Do not infer or estimate values the paper does not explicitly state.
- Numbers are mandatory where the paper provides them — do not round or paraphrase to vague qualifiers like "large dataset".
- For benchmarks, always report the exact numeric score when available. If the paper claims SOTA without giving the prior baseline number, note that explicitly.

```json
{
  "name": "str — full model name and any named variants in the family (e.g. EDEN-28B, EDEN-LSR, EDEN-BR)",
  
  "release_date": "str - release date of the paper formatted as DD-MM-YYYY",

  "parameter_count": ["str — list each named variant as a separate string, e.g. '100M', '1B', '7B', '28B'"],

  "input_modalities": [
    {
      "name": "str — biological modality name (e.g. DNA, RNA, Amino Acid, DNA+RNA)",
      "tokenizer": "str — exact tokenization scheme: specify nucleotide-level vs k-mer (and k), overlapping vs non-overlapping, BPE (include vocab size), or continuous float. Include effective vocabulary size and context length in tokens."
    }
  ],

  "output_modalities": [
    {
      "name": "str — biological modality of the model output (e.g. DNA, Amino Acid). Note if downstream translation to protein is handled outside the model.",
      "tokenizer": "str — same scheme as input if shared; note if generation is autoregressive next-token or otherwise (e.g. masked, diffusion)"
    }
  ],

  "architectural_choices": "str — complete architecture description. Must include: (1) backbone family and variant (e.g. decoder-only Transformer, BERT-style encoder, Mamba SSM, Hyena, hybrid — never just 'Transformer'); (2) number of layers, attention heads, hidden dimension, FFN dimension for each model size; (3) positional encoding type (RoPE, ALiBi, sinusoidal, learned, none — include RoPE base frequency if reported); (4) attention variant (full, GQA, MQA, sliding window, FlashAttention — specify number of KV heads if GQA/MQA); (5) activation function; (6) any other notable design choices (e.g. control tokens, SwiGLU, mixture-of-experts, reverse-complement equivariance). Reference the implementation framework if stated.",

  "training": [
    {
      "type": "str — type of training run (e.g. 'Self-supervised pretraining — next-token prediction', 'Full-parameter fine-tuning — conditional generation', 'LoRA fine-tuning', 'Linear probe'). Include the model variant this run produces.",
      "data": {
        "dataset_name": "str — name of the dataset. For proprietary datasets, note that. For public datasets, include source (e.g. RefSeq, MGnify, UniRef) and taxonomic/environmental scope.",
        "token_count": "str — number of tokens, base pairs, or sequences used. Always state the unit the paper uses. Note the conversion to tokens if the paper provides it."
      },
      "compute": "str — hardware (GPU type, count), total FLOPs or GPU-hours if reported, wall-clock time if reported. Write 'Not reported' if absent.",
      "notes": ["str — list of additional notable details: optimizer, loss function, LR schedule, batch size, sequence length, any curriculum strategy, data filtering criteria, train/val/test split methodology, etc."]
    }
  ],

  "applications": [
    {
      "name": "str — description of the downstream task: what is being predicted or generated, what the input prompt is, and what the output is.",
      "benchmarks": [
        {
          "name": "str — name of the benchmark or experimental assay, including the number of test samples where reported",
          "score": "str — model score on the metric (e.g. Spearman r=0.61, hit rate=53.6%, MIC ≤4 µmol/L for N strains). Include the best baseline and which model it is. If the paper claims SOTA without a numeric baseline, state that explicitly."
        }
      ]
    }
  ],

  "limitations": ["str — bullet list of limitations the authors explicitly acknowledge. Author-flagged only — no editorial additions. If no limitations section exists, write 'None explicitly flagged.'"]
}
```

If the parameter count is missing from the paper, perform a web search to get that information.

---

- EDEN example
    
    ```json
    {
      "name": "EDEN (Environmentally-Derived Evolutionary Network)",
    
      "parameter_count": ["100M", "1B", "7B", "28B"],
    
      "input_modalities": [
        {
          "name": "DNA",
          "tokenizer": "single-nucleotide (byte-level tokenizer; effective vocabulary of 4 bases drawn from a 512-character full vocabulary; sliding windows of 8,192 tokens with 200 bp overlap between consecutive windows)"
        }
      ],
    
      "output_modalities": [
        {
          "name": "DNA",
          "tokenizer": "single-nucleotide (same vocabulary and tokenization as input; autoregressive next-token generation; decoded DNA is translated to protein in downstream application pipelines)"
        }
      ],
    
      "architectural_choices": "Decoder-only Transformer (causal language model), following the Llama 3.1 architecture. Implemented via NVIDIA BioNeMo (NeMo 2.0 / Megatron-LM). All model sizes share: 8 key-value heads (GQA), SwiGLU activation, RoPE positional encoding with base frequency set to 500,000, vocabulary size 512, and context length 8,192 tokens. Per-size hyperparameters: 100M — 12 layers, d_model=512, d_ff=2048, 8 attention heads; 1B — 16 layers, d_model=2048, d_ff=8192, 16 attention heads; 7B — 32 layers, d_model=4096, d_ff=14336, 32 attention heads; 28B — 48 layers, d_model=6144, d_ff=26368, 48 attention heads. Training used bfloat16 mixed precision with FP8 hybrid mode. Inference backend: NVIDIA BioNeMo v2.6.3 and vLLM v0.11.0 (FlashInfer v0.4.1 for attention). Embedding layer initialized from N(0,1.0) per Takase & Kiyono (2025) for training stability; remaining parameters use standard Megatron initialization.",
    
      "training": [
        {
          "type": "Self-supervised pretraining — next-token prediction (causal language modeling); scaling sweep across 100M, 1B, and 7B",
          "data": {
            "dataset_name": "BaseData (Basecamp Research proprietary metagenomic corpus)",
            "token_count": "350 billion nucleotide tokens (matched subset used for all three sizes to enable fair scaling-law comparison)"
          },
          "notes": [
            "Parallel OG2 run: 100M, 1B, 7B models also trained on the metagenomic portion of OpenGenome-2 (OG2) using the same 350B nucleotide budget, for scaling-law comparison only",
            "BaseData mean contig length ~18.6 kb vs OG2 ~4.0 kb; median ORFs per contig: BaseData ~20.2, OG2 ~4.9",
            "Fitted scaling exponents (log-log power law, perplexity vs FLOPs): BaseData b≈0.058, OG2 b≈0.047 — BaseData shows steeper scaling efficiency",
            "7B BaseData model achieves lower test perplexity than 7B OG2 model; 100M OG2 outperforms 100M BaseData (capacity crossover consistent with quality-aware scaling framework)",
            "No human, lab, or clinical sequences in pretraining data; eukaryotic viral genomes explicitly filtered out via geNomad"
          ]
        },
        {
          "type": "Self-supervised pretraining — next-token prediction; full run on entire BaseData corpus (EDEN-28B)",
          "data": {
            "dataset_name": "BaseData (Basecamp Research proprietary metagenomic corpus)",
            "token_count": "9.7 trillion nucleotide tokens"
          },
          "notes": [
            "Optimizer: AdamW (β1=0.9, β2=0.95, ε=1e-8, weight decay=0.01), global norm gradient clipping=1.0",
            "LR schedule: cosine decay with linear warmup over first 2,500 steps; peak LR=3e-5, minimum LR=6e-7; total 640,920 optimizer steps",
            "Global batch size: 2,016 sequences × 8,192 tokens = ~16.52 million tokens per optimizer step",
            "Parallel configuration: tensor parallelism=2 with sequence parallelism, data parallelism=504, micro-batch=1, gradient accumulation=4",
            "Hardware: 1,008 NVIDIA H200 GPUs (141 GB HBM3e, 700W TDP) across 126 nodes; NVLink within node, NVIDIA Quantum-2 InfiniBand 400 Gb/s between nodes",
            "Total training compute: up to 1.95×10^24 FLOPs",
            "Training remained stable throughout; occasional loss spikes observed but no intervention required",
            "EDEN-28B test perplexity falls near extrapolation of scaling fit from smaller models, confirming continued efficient scaling"
          ]
        },
        {
          "type": "Supervised fine-tuning (full-parameter) — EDEN-LSR; conditional LSR generation from attachment-site DNA prompts",
          "data": {
            "dataset_name": "Proprietary LSR–attachment site pairs mined from BaseData via bioinformatics pipeline (attL-concatenated att-site + LSR ORF format)",
            "token_count": "Millions of curated att-LSR sequence pairs; paper reports ~4 million distinct sites used for EDEN-28B fine-tuning (per Figure 3D axis label); exact token count not reported"
          },
          "notes": [
            "Base model: EDEN-28B",
            "Optimizer: Adam; LR warmed to 9e-6 then decayed via cosine annealing",
            "Batch size: 32",
            "Clustered at 70% sequence identity (MMseqs2); cluster singletons held out as validation; checkpoint with lowest cross-entropy on validation set retained",
            "Fine-tuning format: attL sequence (attBoP' = 60 nt, or attB-half = 30 nt) concatenated with LSR ORF; control tokens at termini",
            "In silico success rate (domain presence) scales strongly with base model tokens and parameter count across all tested sizes (1B, 7B, 28B)"
          ]
        },
        {
          "type": "Supervised fine-tuning (full-parameter) — EDEN-BR; conditional bridge recombinase generation from bRNA guide prompts",
          "data": {
            "dataset_name": "Proprietary bridge recombinase genomic regions from BaseData (PF01548/PF02371 domain-containing ORFs + 1 kb flanking context)",
            "token_count": "6,183,225 sequences; exact nucleotide token count not reported"
          },
          "notes": [
            "Base model: EDEN-28B",
            "21,500 fine-tuning steps using BioNeMo codebase",
            "Train/validation/test split 80/10/10 after 80% identity clustering with MMseqs2 to prevent data leakage",
            "Evaluation benchmark: 239 BR sequences (72 public, 167 proprietary); not used in fine-tuning",
            "EDEN-BR improves BR generation rate by >8-fold vs base model when prompted with full guide RNA"
          ]
        },
        {
          "type": "Supervised fine-tuning (full-parameter) — EDEN-AMP-Context; genomic-context-conditioned antimicrobial peptide generation",
          "data": {
            "dataset_name": "Predicted AMP-containing genomic context sequences from BaseData (8 kb context windows surrounding smORFs with predicted MIC ≤ 64 µM)",
            "token_count": "~115 million tokens across >15,000 sequences"
          },
          "notes": [
            "Base model: EDEN-28B",
            "Generates AMPs by prompting on upstream genomic context (300 bp or 1 kb)",
            "80/10/10 train/val/test split",
            "Generates context-similar sequences; higher similarity to BaseData and DRAMP reference AMPs compared to EDEN-AMP-Tags model"
          ]
        },
        {
          "type": "Supervised fine-tuning (full-parameter) — EDEN-AMP-Tags; pathogen-tag-conditioned antimicrobial peptide generation",
          "data": {
            "dataset_name": "Predicted AMP sequences from BaseData with APEX-derived pathogen-specific control tags (11 pathogen tags; predicted MIC ≤ 64 µM for any pathogen)",
            "token_count": "~64 million tokens across >1.5 million sequences"
          },
          "notes": [
            "Base model: EDEN-28B",
            "Format: <start><pathogen_tags><ATG...sequence><stop>",
            "Enables conditional generation toward specific pathogen targets; increases predicted AMPs for E. coli ATCC 11775 by ~16-fold vs unconditional generation",
            "Generates more novel sequences (lower similarity to training data) than EDEN-AMP-Context"
          ]
        },
        {
          "type": "Supervised fine-tuning (full-parameter) — EDEN-Microbiome; biome-conditioned synthetic metagenome generation",
          "data": {
            "dataset_name": "Single digestive-system microbiome sample from BaseData (160,885 assembled contigs)",
            "token_count": "Not reported as token count; 160,885 contigs fine-tuned for 1.5 epochs"
          },
          "notes": [
            "Base model: EDEN-28B",
            "Biome selected: 'digestive system' (MGnify lineage hierarchy) based on distinct KEGG annotation profile and GC range 47–55%",
            "Inference via vLLM to generate >100,000 sequences of 10 kb each (~1 gigabase total synthetic metagenome)",
            "Second-round generation used to extend prophage sequences to full host-flanked prophage contexts (~21 kb)"
          ]
        }
      ],
    
      "applications": [
        {
          "name": "Protein-coding gene mutational effect prediction (zero-shot) — predicting fitness consequences of single-amino-acid substitutions in prokaryotic genes using DNA log-likelihood scoring",
          "benchmarks": [
            {
              "name": "RNAGym DMS benchmark (prokaryotic protein-coding gene subset)",
              "score": "EDEN-28B achieves highest mean absolute Spearman correlation averaged across prokaryotic DMS datasets, outperforming Evo2-40B, Evo2-7B, Evo1, Evo1.5, RNAErnie, Nucleotide Transformer, RNA-FM, rinalmo, and GenSLM. Exact per-dataset numeric values reported only in Figure 2A (not extracted from figure); paper explicitly states SOTA on β-lactamase E. coli even though the gene is present in competing models' training data"
            }
          ]
        },
        {
          "name": "Gene autocompletion — generating the full coding sequence of conserved bacterial genes from a 20% sequence prompt; quality assessed by structural recovery (TM-score) and sequence identity to natural protein",
          "benchmarks": [
            {
              "name": "Conserved bacterial gene recovery (RecA/B. subtilis, SecY/S. coelicolor, FtsZ/E. coli); 100 generations per gene; n=100",
              "score": "EDEN-28B TM-scores consistently exceed 0.8 against native protein structures (ESMFold + USalign). Generated sequences span wider sequence space than Evo2-40B while maintaining equivalent structural homology"
            }
          ]
        },
        {
          "name": "Operon and long-context synteny generation — generating correct multi-gene operons and maintaining coding density beyond the 8,192-token context window",
          "benchmarks": [
            {
              "name": "S10 ribosomal operon completion benchmark (10 RefSeq reference assemblies; 14,000 bp generation window; 100 generations per prompt)",
              "score": "EDEN-28B maintains coding density >0.7 and >95% sequence complexity (DUST unmasked) beyond the 8,192-token context window up to ~14 kbp. Correct gene order and orientation (S10→SPC operon) reproduced. Individual proteins: TM-scores 0.88–0.99 vs native, pLDDT 85–95, at sequence identities 42–70%. Performance matches or exceeds Evo2-40B-8k at equivalent prompt length"
            }
          ]
        },
        {
          "name": "AI-Programmable Gene Insertion (aiPGI) — Large Serine Recombinase (LSR) design: generating de novo functional LSR proteins conditioned on a short DNA attachment-site prompt",
          "benchmarks": [
            {
              "name": "In vitro IVTT recombination assay on 176 EDEN-LSR generations from 9 wild-type att-site prompts",
              "score": "Overall functional hit rate: 53.6% (attBoP' prompt: 48.1%; attB-half prompt: 63.2%). 23/176 (13%) match or exceed wild-type LSR activity. Most divergent active LSR: 52% sequence identity to matched native. Domain architecture correct (resolvase + recombinase + zinc beta ribbon) in >74% of all generations"
            },
            {
              "name": "Human pseudosite recombination: 14 therapeutically relevant human genomic loci (10 disease loci + 4 safe harbor sites), ~10 candidates tested per locus",
              "score": "Active LSRs generated for all 14 pseudosites. Overall success rate: 48%. Best prompts (safe harbor 2/3/4): 66% hit rate. Lowest (DMD-intron 9): 20%. 27/168 tested (16%) at or above native PRT075 activity level"
            },
            {
              "name": "CAR-T cell CD19 insertion in primary human T cells (20 EDEN-LSR variants based on PRT075)",
              "score": "50% of EDEN-generated LSRs showed significant CAR insertion (p<0.05 vs empty cargo control); 1/20 achieved equivalent activity to wild-type PRT075"
            }
          ]
        },
        {
          "name": "AI-Programmable Gene Insertion (aiPGI) — Bridge Recombinase (BR) design: generating novel bridge recombinase proteins from non-coding guide RNA (bRNA) prompts",
          "benchmarks": [
            {
              "name": "IVTT recombination assay on 49 EDEN-BR generations (prompted with 100% bRNA length)",
              "score": "2/49 sequences active (DF3843 and DF3881). DF3843: ≤85.0% identity to any BaseData sequence, 34.5% identity to ISCro4, TM-score=0.937, RMSD=2.57. DF3881: ≤65.8% identity to any BaseData sequence, 27.4% identity to ISCro4, TM-score=0.930, RMSD=3.89. Both retain high-confidence predicted structures (pLDDT >90)"
            }
          ]
        },
        {
          "name": "De novo antimicrobial peptide (AMP) design — generating functional, novel AMPs against multidrug-resistant pathogens",
          "benchmarks": [
            {
              "name": "In vitro MIC determination across 20 gram-negative and gram-positive pathogen strains; 33 generated peptides synthesized and tested",
              "score": "32/33 peptides (97%) active at MIC ≤64 µmol/L. 27/33 active across ≥5 strains. Gram-negative top hits: MIC 1–4 µmol/L against A. baumannii ATCC 19606, E. coli, K. pneumoniae, and Salmonella strains. All tested sequences had Smith-Waterman similarity score <0.7 to any known AMP in DRAMP (v4.0)"
            }
          ]
        },
        {
          "name": "Gigabase-scale synthetic microbiome generation — generating a synthetic digestive-system metagenome with correct biome-specific taxonomic, metabolic, and prophage architecture",
          "benchmarks": [
            {
              "name": "Kraken2 taxonomic profiling of >100,000 generated 10-kb sequences",
              "score": "9,067 taxonomic units identified; 9,006/9,067 (99%) shared with natural digestive system samples in BaseData; 7,533/9,067 (83%) shared with fine-tuning sample specifically; >1,500 species outside the fine-tuning sample. Synthetic metagenome placed in correct digestive-system cluster in Jaccard-distance UMAP of all BaseData biomes"
            },
            {
              "name": "Metabolic pathway enrichment (GSEApy on 16 digestive-system-specific KEGG pathways)",
              "score": "All 16 pathways enriched in synthetic metagenome at ≥60% completion rate. Pathways include branched-chain AA biosynthesis, thiamine diphosphate biosynthesis, histidine/purine/pyrimidine biosynthesis, coenzyme A biosynthesis, and others"
            },
            {
              "name": "Prophage generation: geNomad annotation of second-round generations",
              "score": "21 kb generated sequence contains 7 kb prophage (geNomad score 0.9988), classified as Caudioviricetes; flanked by Streptomyces host sequence on both sides; confirmed holin and tail gene annotation via pharokka/phold"
            }
          ]
        }
      ]
    }
    ```
