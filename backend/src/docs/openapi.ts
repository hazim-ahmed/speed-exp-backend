export const openApiSpec = {
  openapi: '3.0.3',
  info: {
    title: 'Speed-Exp Contracting Accounting & Cash Custody API',
    version: '1.0.0',
    description: [
      'REST API لإدارة يوميات القبض والصرف والعهدة النقدية والحسابات البنكية والشيكات وحسابات المقاولين وربحية المشاريع (مراكز التكلفة).',
      '',
      '### اصطلاح تسمية الحقول (Field Casing Convention)',
      '- **المدخلات (Requests & Query Parameters):** جميع الحقول تستخدم `camelCase`.',
      '- **المخرجات (Responses):** تغلف الاستجابات الناجحة في `{ "success": true, "data": ... }`، بينما تغلف الأخطاء في `{ "success": false, "error": { "code", "message", "details?" } }`.',
      '  - **نماذج قاعدة البيانات المحفوظة (Persisted Models):** تستخدم `snake_case` (مثل `cost_center_code`, `voucher_no`, `payment_method`, `current_status`, `original_agreed_amount`, `attachment_type`) في نقاط النهاية الخاصة بـ Projects, Expense Categories, Contractors, Contractor Accounts, Vouchers, Cheques, Bank Accounts, Attachments, و `/auth/me`.',
      '  - **التقارير والكشوفات المحسوبة وتسجيل الدخول (Computed Statements, Reports, Journals & Login):** تستخدم `camelCase` (مثل `fullName`, `currentAgreedAmount`, `netPaid`, `profitAndLoss`, `cashCustodySummary`) في `/auth/login`, `/contractor-accounts/{id}/statement`, `/custody/{id}/statement`, `/bank-accounts/{id}/statement`, `/journals/daily`, و `/reports/projects/{id}/pnl`.',
    ].join('\n'),
  },
  servers: [
    {
      url: '/api/v1',
      description: 'API v1 base path',
    },
  ],
  components: {
    securitySchemes: {
      bearerAuth: {
        type: 'http',
        scheme: 'bearer',
        bearerFormat: 'JWT',
      },
    },
    schemas: {
      ErrorResponse: {
        type: 'object',
        properties: {
          success: { type: 'boolean', example: false },
          error: {
            type: 'object',
            properties: {
              code: { type: 'string', example: 'INSUFFICIENT_CUSTODY_BALANCE' },
              message: { type: 'string', example: 'رصيد العهدة النقدية غير كافٍ لتنفيذ الصرف' },
              details: { nullable: true },
            },
          },
        },
      },
      LoginRequest: {
        type: 'object',
        required: ['loginName', 'password'],
        properties: {
          loginName: { type: 'string', example: 'admin' },
          password: { type: 'string', example: 'change_me_admin_password' },
        },
      },
      CreateProjectRequest: {
        type: 'object',
        required: ['costCenterCode', 'name'],
        properties: {
          costCenterCode: { type: 'string', example: '111' },
          name: { type: 'string', example: 'مشروع الفلل السكنية' },
          status: { type: 'string', enum: ['active', 'completed', 'on_hold'], default: 'active' },
        },
      },
      UpdateProjectRequest: {
        type: 'object',
        properties: {
          name: { type: 'string', example: 'مشروع الفلل السكنية - المرحلة الثانية' },
          status: { type: 'string', enum: ['active', 'completed', 'on_hold'] },
        },
      },
      CreateExpenseCategoryRequest: {
        type: 'object',
        required: ['name'],
        properties: {
          name: { type: 'string', example: 'مواد ونقل' },
        },
      },
      UpdateExpenseCategoryRequest: {
        type: 'object',
        properties: {
          name: { type: 'string', example: 'مواد بناء ونقل' },
          isActive: { type: 'boolean', example: true },
        },
      },
      CreateContractorRequest: {
        type: 'object',
        required: ['name'],
        properties: {
          name: { type: 'string', example: 'علي حميد' },
          phone: { type: 'string', nullable: true, example: '0500000001' },
          referenceNo: { type: 'string', nullable: true, example: 'C-001' },
        },
      },
      UpdateContractorRequest: {
        type: 'object',
        properties: {
          name: { type: 'string', example: 'علي حميد للمقاولات' },
          phone: { type: 'string', nullable: true, example: '0500000002' },
          referenceNo: { type: 'string', nullable: true, example: 'C-001' },
          isActive: { type: 'boolean', example: true },
        },
      },
      CreateContractorAccountRequest: {
        type: 'object',
        required: ['contractorId', 'projectId', 'originalAgreedAmount', 'agreedOn', 'workDescription'],
        properties: {
          contractorId: { type: 'integer' },
          projectId: { type: 'integer' },
          originalAgreedAmount: { type: 'string', example: '30000.00' },
          agreedOn: { type: 'string', format: 'date', example: '2026-01-01' },
          workDescription: { type: 'string', example: 'أعمال لياسة وبلاط' },
          agreementReference: { type: 'string', nullable: true },
        },
      },
      CreateAdjustmentRequest: {
        type: 'object',
        required: ['adjustmentType', 'amount', 'effectiveDate', 'reason'],
        properties: {
          adjustmentType: { type: 'string', enum: ['increase', 'decrease'] },
          amount: { type: 'string', example: '5000.00' },
          effectiveDate: { type: 'string', format: 'date' },
          reason: { type: 'string' },
        },
      },
      CreateCustodyRequest: {
        type: 'object',
        required: ['name', 'openedOn'],
        properties: {
          holderUserId: { type: 'integer' },
          name: { type: 'string', example: 'العهدة النقدية الرئيسية' },
          openedOn: { type: 'string', format: 'date' },
          openingBalance: { type: 'string', example: '10000.00' },
        },
      },
      CreateBankAccountRequest: {
        type: 'object',
        required: ['bankName', 'accountLabel', 'accountLast4', 'openedOn'],
        properties: {
          bankName: { type: 'string', example: 'مصرف الراجحي' },
          accountLabel: { type: 'string', example: 'حساب المشاريع' },
          accountLast4: { type: 'string', example: '4321' },
          openedOn: { type: 'string', format: 'date' },
          openingBalance: { type: 'string', example: '100000.00' },
        },
      },
      VoucherLineInput: {
        type: 'object',
        required: ['amount'],
        properties: {
          amount: { type: 'string', example: '12000.00' },
          projectId: { type: 'integer', nullable: true },
          contractorAccountId: { type: 'integer', nullable: true },
          expenseCategoryId: { type: 'integer', nullable: true },
          revenueEntryId: { type: 'integer', nullable: true },
          costEntryId: { type: 'integer', nullable: true },
          relatedLineId: { type: 'integer', nullable: true },
          description: { type: 'string', nullable: true },
        },
      },
      CreateVoucherRequest: {
        type: 'object',
        required: ['direction', 'purpose', 'paymentMethod', 'amount', 'voucherDate', 'partyName', 'lines'],
        properties: {
          direction: { type: 'string', enum: ['receipt', 'disbursement'] },
          purpose: {
            type: 'string',
            enum: [
              'contractor_payment',
              'direct_expense',
              'client_receipt',
              'custody_funding',
              'custody_return',
              'correction',
              'other',
            ],
          },
          paymentMethod: { type: 'string', enum: ['cash', 'bank_transfer', 'cheque'] },
          amount: { type: 'string', example: '12000.00' },
          voucherDate: { type: 'string', format: 'date' },
          partyName: { type: 'string', example: 'علي حميد' },
          description: { type: 'string', nullable: true },
          relatedVoucherId: { type: 'integer', nullable: true },
          bankAccountId: { type: 'integer', nullable: true },
          bankReference: { type: 'string', nullable: true },
          bankExecutionDate: { type: 'string', format: 'date', nullable: true },
          cheque: {
            type: 'object',
            nullable: true,
            properties: {
              bankAccountId: { type: 'integer' },
              chequeNo: { type: 'string' },
              issuedOn: { type: 'string', format: 'date' },
              dueOn: { type: 'string', format: 'date' },
            },
          },
          lines: {
            type: 'array',
            minItems: 1,
            items: { $ref: '#/components/schemas/VoucherLineInput' },
          },
        },
      },
      ConfirmVoucherRequest: {
        type: 'object',
        description: 'حقول اختيارية لاستكمال بيانات التحويل البنكي أو الشيك عند تأكيد السند المسودة.',
        properties: {
          bankAccountId: { type: 'integer', example: 1 },
          bankReference: { type: 'string', example: 'TRF-2026-001' },
          bankExecutionDate: { type: 'string', format: 'date', example: '2026-01-15' },
          cheque: {
            type: 'object',
            properties: {
              bankAccountId: { type: 'integer', example: 1 },
              chequeNo: { type: 'string', example: 'CHQ-2026-01' },
              issuedOn: { type: 'string', format: 'date', example: '2026-01-15' },
              dueOn: { type: 'string', format: 'date', example: '2026-01-30' },
            },
          },
        },
      },
      CancelDraftVoucherRequest: {
        type: 'object',
        properties: {
          reason: { type: 'string', example: 'إلغاء المسودة لعدم الحاجة' },
        },
      },
      CorrectVoucherLineInput: {
        type: 'object',
        required: ['relatedLineId', 'amount'],
        properties: {
          relatedLineId: { type: 'integer', example: 10 },
          amount: { type: 'string', example: '2000.00' },
          description: { type: 'string', nullable: true, example: 'استرجاع جزئي' },
        },
      },
      CorrectVoucherRequest: {
        type: 'object',
        required: ['voucherDate', 'reason', 'lines'],
        properties: {
          paymentMethod: { type: 'string', enum: ['cash', 'bank_transfer'], example: 'cash' },
          voucherDate: { type: 'string', format: 'date', example: '2026-01-20' },
          reason: { type: 'string', example: 'تصحيح خطأ في مبلغ الدفعة' },
          partyName: { type: 'string', example: 'علي حميد' },
          description: { type: 'string', nullable: true },
          bankAccountId: { type: 'integer', nullable: true },
          bankReference: { type: 'string', nullable: true },
          bankExecutionDate: { type: 'string', format: 'date', nullable: true },
          lines: {
            type: 'array',
            minItems: 1,
            items: { $ref: '#/components/schemas/CorrectVoucherLineInput' },
          },
        },
      },
      ChequeEventRequest: {
        type: 'object',
        required: ['eventDate'],
        properties: {
          eventDate: { type: 'string', format: 'date' },
          note: { type: 'string', nullable: true },
        },
      },
      CreateRevenueRequest: {
        type: 'object',
        required: ['clientName', 'amount', 'effectiveDate'],
        properties: {
          clientName: { type: 'string' },
          amount: { type: 'string', example: '30000.00' },
          effectiveDate: { type: 'string', format: 'date' },
          referenceNo: { type: 'string', nullable: true },
          description: { type: 'string', nullable: true },
          relatedEntryId: { type: 'integer', nullable: true },
        },
      },
      CreateCostEntryRequest: {
        type: 'object',
        required: ['costType', 'amount', 'effectiveDate'],
        properties: {
          costType: { type: 'string', enum: ['contractor_work', 'direct_expense'] },
          contractorAccountId: { type: 'integer', nullable: true },
          expenseCategoryId: { type: 'integer', nullable: true },
          amount: { type: 'string', example: '20000.00' },
          effectiveDate: { type: 'string', format: 'date' },
          referenceNo: { type: 'string', nullable: true },
          description: { type: 'string', nullable: true },
          relatedEntryId: { type: 'integer', nullable: true },
        },
      },
      LoginResponse: {
        type: 'object',
        description: 'مثال استجابة تسجيل الدخول (camelCase)',
        properties: {
          success: { type: 'boolean', example: true },
          data: {
            type: 'object',
            properties: {
              token: { type: 'string', example: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...' },
              user: {
                type: 'object',
                properties: {
                  id: { type: 'integer', example: 1 },
                  fullName: { type: 'string', example: 'مدير النظام' },
                  loginName: { type: 'string', example: 'admin' },
                  role: { type: 'string', example: 'admin' },
                },
              },
            },
          },
        },
      },
      ProjectModel: {
        type: 'object',
        description: 'نموذج المشروع المحفوظ (snake_case)',
        properties: {
          id: { type: 'integer', example: 1 },
          cost_center_code: { type: 'string', example: '111' },
          name: { type: 'string', example: 'مشروع الفلل السكنية' },
          status: { type: 'string', enum: ['active', 'completed', 'on_hold'], example: 'active' },
          created_at: { type: 'string', format: 'date-time' },
          updated_at: { type: 'string', format: 'date-time' },
        },
      },
      ExpenseCategoryModel: {
        type: 'object',
        description: 'نموذج بند المصروف المحفوظ (snake_case)',
        properties: {
          id: { type: 'integer', example: 1 },
          name: { type: 'string', example: 'مواد ونقل' },
          is_active: { type: 'boolean', example: true },
          created_at: { type: 'string', format: 'date-time' },
        },
      },
      ContractorModel: {
        type: 'object',
        description: 'نموذج المقاول المحفوظ (snake_case)',
        properties: {
          id: { type: 'integer', example: 1 },
          name: { type: 'string', example: 'علي حميد' },
          phone: { type: 'string', nullable: true, example: '0500000001' },
          reference_no: { type: 'string', nullable: true, example: 'C-001' },
          is_active: { type: 'boolean', example: true },
          created_at: { type: 'string', format: 'date-time' },
          updated_at: { type: 'string', format: 'date-time' },
        },
      },
      VoucherLineModel: {
        type: 'object',
        description: 'سطر السند المحفوظ (snake_case)',
        properties: {
          id: { type: 'integer', example: 10 },
          voucher_id: { type: 'integer', example: 5 },
          project_id: { type: 'integer', nullable: true, example: 1 },
          contractor_account_id: { type: 'integer', nullable: true, example: 2 },
          expense_category_id: { type: 'integer', nullable: true },
          revenue_entry_id: { type: 'integer', nullable: true },
          cost_entry_id: { type: 'integer', nullable: true },
          related_line_id: { type: 'integer', nullable: true },
          amount: { type: 'string', example: '12000.00' },
          description: { type: 'string', nullable: true, example: 'دفعة أولى' },
        },
      },
      VoucherModel: {
        type: 'object',
        description: 'نموذج السند المحفوظ (snake_case)',
        properties: {
          id: { type: 'integer', example: 5 },
          voucher_no: { type: 'string', nullable: true, example: 'VCH-2026-0001' },
          status: { type: 'string', enum: ['draft', 'confirmed', 'cancelled'], example: 'confirmed' },
          direction: { type: 'string', enum: ['receipt', 'disbursement'], example: 'disbursement' },
          purpose: { type: 'string', example: 'contractor_payment' },
          payment_method: { type: 'string', enum: ['cash', 'bank_transfer', 'cheque'], example: 'cash' },
          amount: { type: 'string', example: '12000.00' },
          voucher_date: { type: 'string', format: 'date', example: '2026-01-05' },
          party_name: { type: 'string', example: 'علي حميد' },
          description: { type: 'string', nullable: true },
          related_voucher_id: { type: 'integer', nullable: true },
          bank_account_id: { type: 'integer', nullable: true },
          bank_reference: { type: 'string', nullable: true },
          bank_execution_date: { type: 'string', format: 'date', nullable: true },
          confirmed_at: { type: 'string', format: 'date-time', nullable: true },
          lines: {
            type: 'array',
            items: { $ref: '#/components/schemas/VoucherLineModel' },
          },
        },
      },
      ChequeModel: {
        type: 'object',
        description: 'نموذج الشيك المحفوظ (snake_case)',
        properties: {
          id: { type: 'integer', example: 3 },
          voucher_id: { type: 'integer', example: 8 },
          bank_account_id: { type: 'integer', example: 1 },
          cheque_no: { type: 'string', example: 'CHQ-2026-77' },
          amount: { type: 'string', example: '6000.00' },
          issued_on: { type: 'string', format: 'date', example: '2026-02-01' },
          due_on: { type: 'string', format: 'date', example: '2026-02-10' },
          current_status: {
            type: 'string',
            enum: ['issued', 'delivered', 'cleared', 'bounced', 'cancelled'],
            example: 'delivered',
          },
        },
      },
      AttachmentModel: {
        type: 'object',
        description: 'نموذج المرفق المحفوظ (snake_case)',
        properties: {
          id: { type: 'integer', example: 4 },
          voucher_id: { type: 'integer', nullable: true, example: 5 },
          cheque_event_id: { type: 'integer', nullable: true },
          attachment_type: { type: 'string', example: 'transfer_proof' },
          original_name: { type: 'string', example: 'transfer-proof.pdf' },
          storage_key: { type: 'string', example: '9f8e7d6c-....pdf' },
          mime_type: { type: 'string', example: 'application/pdf' },
          size_bytes: { type: 'integer', example: 14280 },
          uploaded_by: { type: 'integer', example: 1 },
          uploaded_at: { type: 'string', format: 'date-time' },
        },
      },
      ContractorAccountStatementResponse: {
        type: 'object',
        description: 'كشف حساب المقاول في المشروع (camelCase)',
        properties: {
          success: { type: 'boolean', example: true },
          data: {
            type: 'object',
            properties: {
              accountId: { type: 'integer', example: 2 },
              contractorId: { type: 'integer', example: 1 },
              contractorName: { type: 'string', example: 'علي حميد' },
              projectId: { type: 'integer', example: 1 },
              costCenterCode: { type: 'string', example: '111' },
              projectName: { type: 'string', example: 'مشروع 111' },
              agreedOn: { type: 'string', format: 'date', example: '2026-01-01' },
              workDescription: { type: 'string', example: 'أعمال لياسة وبلاط' },
              agreementReference: { type: 'string', nullable: true },
              status: { type: 'string', example: 'active' },
              originalAgreedAmount: { type: 'string', example: '30000.00' },
              totalIncreases: { type: 'string', example: '5000.00' },
              totalDecreases: { type: 'string', example: '2000.00' },
              currentAgreedAmount: { type: 'string', example: '33000.00' },
              paidCash: { type: 'string', example: '12000.00' },
              paidBankTransfer: { type: 'string', example: '0.00' },
              paidChequesCleared: { type: 'string', example: '0.00' },
              refundedAmount: { type: 'string', example: '0.00' },
              netPaid: { type: 'string', example: '12000.00' },
              pendingCheques: { type: 'string', example: '6000.00' },
              remainingFromAgreement: { type: 'string', example: '21000.00' },
              availableToPay: { type: 'string', example: '15000.00' },
              executedWorkAmount: { type: 'string', example: '20000.00' },
              dueForExecutedWork: { type: 'string', example: '8000.00' },
            },
          },
        },
      },
      ProjectPnlResponse: {
        type: 'object',
        description: 'تقرير ربح وخسارة المشروع (camelCase)',
        properties: {
          success: { type: 'boolean', example: true },
          data: {
            type: 'object',
            properties: {
              project: {
                type: 'object',
                properties: {
                  id: { type: 'integer', example: 1 },
                  costCenterCode: { type: 'string', example: '111' },
                  name: { type: 'string', example: 'مشروع 111' },
                  status: { type: 'string', example: 'active' },
                },
              },
              asOfDate: { type: 'string', format: 'date', nullable: true, example: '2026-01-31' },
              profitAndLoss: {
                type: 'object',
                properties: {
                  netRecognizedRevenue: { type: 'string', example: '30000.00' },
                  contractorWorkCost: { type: 'string', example: '20000.00' },
                  directExpenseCost: { type: 'string', example: '15000.00' },
                  totalRecognizedCosts: { type: 'string', example: '35000.00' },
                  projectResult: { type: 'string', example: '-5000.00' },
                  resultType: { type: 'string', enum: ['profit', 'loss', 'breakeven'], example: 'loss' },
                },
              },
              cashFlowSummary: {
                type: 'object',
                properties: {
                  totalCollected: { type: 'string', example: '22000.00' },
                  remainingToCollect: { type: 'string', example: '8000.00' },
                  pendingClientCheques: { type: 'string', example: '0.00' },
                  totalContractorsPaid: { type: 'string', example: '12000.00' },
                  totalDirectExpensesPaid: { type: 'string', example: '15000.00' },
                  totalPaid: { type: 'string', example: '27000.00' },
                  totalPendingCheques: { type: 'string', example: '0.00' },
                  totalContractorsRemainingFromAgreement: { type: 'string', example: '18000.00' },
                  totalContractorsDueForExecutedWork: { type: 'string', example: '8000.00' },
                },
              },
              contractors: {
                type: 'array',
                items: { $ref: '#/components/schemas/ContractorAccountStatementResponse/properties/data' },
              },
            },
          },
        },
      },
    },
  },
  security: [{ bearerAuth: [] }],
  paths: {
    '/health': {
      get: {
        tags: ['Health'],
        security: [],
        summary: 'فحص جاهزية الخادم وقاعدة البيانات',
        responses: { '200': { description: 'OK' } },
      },
    },
    '/auth/login': {
      post: {
        tags: ['Auth'],
        security: [],
        summary: 'تسجيل دخول المستخدم المسؤول',
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/LoginRequest' } } },
        },
        responses: {
          '200': {
            description: 'JWT token and user info',
            content: { 'application/json': { schema: { $ref: '#/components/schemas/LoginResponse' } } },
          },
          '401': {
            description: 'Invalid credentials',
            content: { 'application/json': { schema: { $ref: '#/components/schemas/ErrorResponse' } } },
          },
        },
      },
    },
    '/auth/me': {
      get: {
        tags: ['Auth'],
        summary: 'بيانات المستخدم الحالي والعهدة المرتبطة',
        responses: { '200': { description: 'User profile' } },
      },
    },
    '/projects': {
      get: {
        tags: ['Projects'],
        summary: 'عرض المشاريع (مراكز التكلفة)',
        parameters: [
          { name: 'status', in: 'query', schema: { type: 'string', enum: ['active', 'completed', 'on_hold'] } },
          { name: 'search', in: 'query', schema: { type: 'string' } },
        ],
        responses: { '200': { description: 'List of projects' } },
      },
      post: {
        tags: ['Projects'],
        summary: 'إضافة مشروع برقم مركز تكلفة فريد',
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/CreateProjectRequest' } } },
        },
        responses: { '201': { description: 'Created' } },
      },
    },
    '/projects/{id}': {
      get: {
        tags: ['Projects'],
        summary: 'تفاصيل مشروع',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        responses: { '200': { description: 'Project details' } },
      },
      patch: {
        tags: ['Projects'],
        summary: 'تحديث بيانات مشروع',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/UpdateProjectRequest' } } },
        },
        responses: {
          '200': {
            description: 'Updated',
            content: {
              'application/json': {
                schema: {
                  type: 'object',
                  properties: {
                    success: { type: 'boolean', example: true },
                    data: { $ref: '#/components/schemas/ProjectModel' },
                  },
                },
              },
            },
          },
        },
      },
    },
    '/projects/{id}/revenues': {
      get: {
        tags: ['Projects', 'Reports'],
        summary: 'قائمة إيرادات المشروع المثبتة',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        responses: { '200': { description: 'Project revenues' } },
      },
      post: {
        tags: ['Projects', 'Reports'],
        summary: 'إثبات إيراد عميل أو تصحيح إيراد',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/CreateRevenueRequest' } } },
        },
        responses: { '201': { description: 'Created' } },
      },
    },
    '/projects/{id}/costs': {
      get: {
        tags: ['Projects', 'Reports'],
        summary: 'قائمة التكاليف المثبتة وأعمال المقاولين المنفذة للمشروع',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        responses: { '200': { description: 'Project cost entries' } },
      },
      post: {
        tags: ['Projects', 'Reports'],
        summary: 'إثبات عمل مقاول منفذ أو مصروف مباشر للمشروع',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/CreateCostEntryRequest' } } },
        },
        responses: { '201': { description: 'Created' } },
      },
    },
    '/expense-categories': {
      get: {
        tags: ['Expense Categories'],
        summary: 'دليل بنود المصروف',
        responses: {
          '200': {
            description: 'OK',
            content: {
              'application/json': {
                schema: {
                  type: 'object',
                  properties: {
                    success: { type: 'boolean', example: true },
                    data: { type: 'array', items: { $ref: '#/components/schemas/ExpenseCategoryModel' } },
                  },
                },
              },
            },
          },
        },
      },
      post: {
        tags: ['Expense Categories'],
        summary: 'إضافة بند مصروف',
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/CreateExpenseCategoryRequest' } } },
        },
        responses: {
          '201': {
            description: 'Created',
            content: {
              'application/json': {
                schema: {
                  type: 'object',
                  properties: {
                    success: { type: 'boolean', example: true },
                    data: { $ref: '#/components/schemas/ExpenseCategoryModel' },
                  },
                },
              },
            },
          },
        },
      },
    },
    '/expense-categories/{id}': {
      patch: {
        tags: ['Expense Categories'],
        summary: 'تحديث بند مصروف أو تفعيله/تعطيله',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/UpdateExpenseCategoryRequest' } } },
        },
        responses: {
          '200': {
            description: 'Updated',
            content: {
              'application/json': {
                schema: {
                  type: 'object',
                  properties: {
                    success: { type: 'boolean', example: true },
                    data: { $ref: '#/components/schemas/ExpenseCategoryModel' },
                  },
                },
              },
            },
          },
        },
      },
    },
    '/contractors': {
      get: { tags: ['Contractors'], summary: 'قائمة المقاولين', responses: { '200': { description: 'OK' } } },
      post: {
        tags: ['Contractors'],
        summary: 'إضافة مقاول',
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/CreateContractorRequest' } } },
        },
        responses: { '201': { description: 'Created' } },
      },
    },
    '/contractors/{id}': {
      get: {
        tags: ['Contractors'],
        summary: 'ملف المقاول مع تفاصيل حساباته في المشاريع والإجمالي العام',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        responses: { '200': { description: 'Contractor summary' } },
      },
      patch: {
        tags: ['Contractors'],
        summary: 'تحديث بيانات مقاول أو تفعيله/تعطيله',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/UpdateContractorRequest' } } },
        },
        responses: {
          '200': {
            description: 'Updated contractor',
            content: {
              'application/json': {
                schema: {
                  type: 'object',
                  properties: {
                    success: { type: 'boolean', example: true },
                    data: { $ref: '#/components/schemas/ContractorModel' },
                  },
                },
              },
            },
          },
        },
      },
    },
    '/contractor-accounts': {
      post: {
        tags: ['Contractor Accounts'],
        summary: 'فتح حساب اتفاق وحيد لمقاول داخل مشروع',
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/CreateContractorAccountRequest' } } },
        },
        responses: { '201': { description: 'Created' } },
      },
    },
    '/contractor-accounts/{id}/statement': {
      get: {
        tags: ['Contractor Accounts'],
        summary: 'كشف حساب المقاول في المشروع (الاتفاق، المدفوع، المتبقي، الشيكات المعلقة، المتاح للدفع، المستحق عن المنفذ)',
        parameters: [
          { name: 'id', in: 'path', required: true, schema: { type: 'integer' } },
          { name: 'asOfDate', in: 'query', schema: { type: 'string', format: 'date' } },
        ],
        responses: {
          '200': {
            description: 'Contractor account statement',
            content: {
              'application/json': { schema: { $ref: '#/components/schemas/ContractorAccountStatementResponse' } },
            },
          },
        },
      },
    },
    '/contractor-accounts/{id}/adjustments': {
      post: {
        tags: ['Contractor Accounts'],
        summary: 'إضافة زيادة أو تخفيض لاتفاق المقاول مع حفظ السبب والتاريخ',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/CreateAdjustmentRequest' } } },
        },
        responses: { '201': { description: 'Adjustment recorded' } },
      },
    },
    '/custody': {
      post: {
        tags: ['Cash Custody'],
        summary: 'إنشاء العهدة النقدية الوحيدة للمستخدم بالرصيد الافتتاحي',
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/CreateCustodyRequest' } } },
        },
        responses: { '201': { description: 'Created' } },
      },
    },
    '/custody/me': {
      get: {
        tags: ['Cash Custody'],
        summary: 'عرض بيانات العهدة النقدية للمستخدم الحالي ورصيدها الحالي',
        responses: { '200': { description: 'Custody and current balance' } },
      },
    },
    '/custody/{id}/statement': {
      get: {
        tags: ['Cash Custody'],
        summary: 'كشف حركة العهدة النقدية حسب تاريخ الحركة الفعلي',
        parameters: [
          { name: 'id', in: 'path', required: true, schema: { type: 'integer' } },
          { name: 'fromDate', in: 'query', schema: { type: 'string', format: 'date' } },
          { name: 'toDate', in: 'query', schema: { type: 'string', format: 'date' } },
        ],
        responses: { '200': { description: 'Custody statement' } },
      },
    },
    '/bank-accounts': {
      get: { tags: ['Bank Accounts'], summary: 'قائمة الحسابات البنكية والأرصدة الحالية', responses: { '200': { description: 'OK' } } },
      post: {
        tags: ['Bank Accounts'],
        summary: 'إضافة حساب بنكي مع رصيد افتتاحي',
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/CreateBankAccountRequest' } } },
        },
        responses: { '201': { description: 'Created' } },
      },
    },
    '/bank-accounts/{id}/statement': {
      get: {
        tags: ['Bank Accounts'],
        summary: 'كشف الحساب البنكي بالحركات والمرفقات والأرصدة الجارية',
        parameters: [
          { name: 'id', in: 'path', required: true, schema: { type: 'integer' } },
          { name: 'fromDate', in: 'query', schema: { type: 'string', format: 'date' } },
          { name: 'toDate', in: 'query', schema: { type: 'string', format: 'date' } },
        ],
        responses: { '200': { description: 'Bank statement' } },
      },
    },
    '/vouchers': {
      get: {
        tags: ['Vouchers'],
        summary: 'قائمة السندات مع الفلاتر',
        parameters: [
          { name: 'status', in: 'query', schema: { type: 'string', enum: ['draft', 'confirmed', 'cancelled'] } },
          { name: 'direction', in: 'query', schema: { type: 'string', enum: ['receipt', 'disbursement'] } },
          { name: 'paymentMethod', in: 'query', schema: { type: 'string', enum: ['cash', 'bank_transfer', 'cheque'] } },
          { name: 'projectId', in: 'query', schema: { type: 'integer' } },
          { name: 'contractorId', in: 'query', schema: { type: 'integer' } },
          { name: 'bankAccountId', in: 'query', schema: { type: 'integer' } },
          { name: 'fromDate', in: 'query', schema: { type: 'string', format: 'date' } },
          { name: 'toDate', in: 'query', schema: { type: 'string', format: 'date' } },
        ],
        responses: { '200': { description: 'List of vouchers' } },
      },
      post: {
        tags: ['Vouchers'],
        summary: 'إنشاء سند مسودة مع السطور',
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/CreateVoucherRequest' } } },
        },
        responses: { '201': { description: 'Draft voucher created' } },
      },
    },
    '/vouchers/{id}': {
      get: {
        tags: ['Vouchers'],
        summary: 'عرض تفاصيل السند',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        responses: {
          '200': {
            description: 'Voucher details',
            content: {
              'application/json': {
                schema: {
                  type: 'object',
                  properties: {
                    success: { type: 'boolean', example: true },
                    data: { $ref: '#/components/schemas/VoucherModel' },
                  },
                },
              },
            },
          },
        },
      },
      put: {
        tags: ['Vouchers'],
        summary: 'تعديل سند مسودة',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/CreateVoucherRequest' } } },
        },
        responses: {
          '200': {
            description: 'Draft updated',
            content: {
              'application/json': {
                schema: {
                  type: 'object',
                  properties: {
                    success: { type: 'boolean', example: true },
                    data: { $ref: '#/components/schemas/VoucherModel' },
                  },
                },
              },
            },
          },
        },
      },
    },
    '/vouchers/{id}/cancel-draft': {
      post: {
        tags: ['Vouchers'],
        summary: 'إلغاء سند مسودة قبل تأكيده',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        requestBody: {
          required: false,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/CancelDraftVoucherRequest' } } },
        },
        responses: {
          '200': {
            description: 'Draft cancelled',
            content: {
              'application/json': {
                schema: {
                  type: 'object',
                  properties: {
                    success: { type: 'boolean', example: true },
                    data: { $ref: '#/components/schemas/VoucherModel' },
                  },
                },
              },
            },
          },
          '409': {
            description: 'Only draft vouchers can be cancelled',
            content: { 'application/json': { schema: { $ref: '#/components/schemas/ErrorResponse' } } },
          },
        },
      },
    },
    '/vouchers/{id}/confirm': {
      post: {
        tags: ['Vouchers'],
        summary: 'تأكيد السند (بآلية ذرية آمنة للتزامن وإعادة المحاولة)',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        requestBody: {
          required: false,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/ConfirmVoucherRequest' } } },
        },
        responses: {
          '200': {
            description: 'Confirmed voucher',
            content: {
              'application/json': {
                schema: {
                  type: 'object',
                  properties: {
                    success: { type: 'boolean', example: true },
                    data: { $ref: '#/components/schemas/VoucherModel' },
                    idempotent: { type: 'boolean', example: false },
                  },
                },
              },
            },
          },
          '409': {
            description: 'Insufficient custody balance or invalid state',
            content: { 'application/json': { schema: { $ref: '#/components/schemas/ErrorResponse' } } },
          },
        },
      },
    },
    '/vouchers/{id}/correct': {
      post: {
        tags: ['Vouchers'],
        summary: 'تسجيل إلغاء أو تصحيح/استرجاع مرتبط بالسند الأصلي وسطره',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/CorrectVoucherRequest' } } },
        },
        responses: {
          '201': {
            description: 'Correction voucher created',
            content: {
              'application/json': {
                schema: {
                  type: 'object',
                  properties: {
                    success: { type: 'boolean', example: true },
                    data: {
                      type: 'object',
                      properties: {
                        correctionVoucher: { $ref: '#/components/schemas/VoucherModel' },
                        confirmed: { type: 'boolean', example: true },
                      },
                    },
                  },
                },
              },
            },
          },
        },
      },
    },
    '/vouchers/{id}/pdf': {
      get: {
        tags: ['Vouchers', 'Printing'],
        summary: 'توليد وطباعة PDF عربي للسند النقدي المؤكد من بياناته المحفوظة',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        responses: {
          '200': {
            description: 'PDF document',
            content: { 'application/pdf': { schema: { type: 'string', format: 'binary' } } },
          },
        },
      },
    },
    '/cheques': {
      get: {
        tags: ['Cheques'],
        summary: 'قائمة الشيكات',
        parameters: [
          {
            name: 'status',
            in: 'query',
            schema: { type: 'string', enum: ['issued', 'delivered', 'cleared', 'bounced', 'cancelled'] },
          },
          { name: 'bankAccountId', in: 'query', schema: { type: 'integer' } },
          { name: 'fromDueDate', in: 'query', schema: { type: 'string', format: 'date' } },
          { name: 'toDueDate', in: 'query', schema: { type: 'string', format: 'date' } },
        ],
        responses: {
          '200': {
            description: 'OK',
            content: {
              'application/json': {
                schema: {
                  type: 'object',
                  properties: {
                    success: { type: 'boolean', example: true },
                    data: { type: 'array', items: { $ref: '#/components/schemas/ChequeModel' } },
                  },
                },
              },
            },
          },
        },
      },
    },
    '/cheques/{id}': {
      get: {
        tags: ['Cheques'],
        summary: 'تفاصيل الشيك وسجل أحداثه',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        responses: { '200': { description: 'Cheque details' } },
      },
    },
    '/cheques/{id}/deliver': {
      post: {
        tags: ['Cheques'],
        summary: 'تسجيل تسليم الشيك (يصبح معلقًا في حساب المقاول)',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/ChequeEventRequest' } } },
        },
        responses: { '200': { description: 'Cheque delivered' } },
      },
    },
    '/cheques/{id}/clear': {
      post: {
        tags: ['Cheques'],
        summary: 'تسوية وصرف الشيك (ينشئ قيدًا بنكيًا واحدًا وآمن عند إعادة المحاولة)',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/ChequeEventRequest' } } },
        },
        responses: { '200': { description: 'Cheque cleared' } },
      },
    },
    '/cheques/{id}/bounce': {
      post: {
        tags: ['Cheques'],
        summary: 'تسجيل ارتداد الشيك قبل الصرف وفك المبلغ المعلق',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/ChequeEventRequest' } } },
        },
        responses: { '200': { description: 'Cheque bounced' } },
      },
    },
    '/cheques/{id}/cancel': {
      post: {
        tags: ['Cheques'],
        summary: 'إلغاء الشيك قبل الصرف وفك المبلغ المعلق',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        requestBody: {
          required: true,
          content: { 'application/json': { schema: { $ref: '#/components/schemas/ChequeEventRequest' } } },
        },
        responses: { '200': { description: 'Cheque cancelled' } },
      },
    },
    '/attachments': {
      post: {
        tags: ['Attachments'],
        summary: 'رفع مرفق إثبات (PDF/JPG/PNG/WEBP) وربطه بسند أو حدث شيك',
        requestBody: {
          required: true,
          content: {
            'multipart/form-data': {
              schema: {
                type: 'object',
                required: ['file', 'attachmentType'],
                properties: {
                  file: { type: 'string', format: 'binary' },
                  voucherId: { type: 'integer' },
                  chequeEventId: { type: 'integer' },
                  attachmentType: { type: 'string', example: 'transfer_proof' },
                },
              },
            },
          },
        },
        responses: {
          '201': {
            description: 'Uploaded',
            content: {
              'application/json': {
                schema: {
                  type: 'object',
                  properties: {
                    success: { type: 'boolean', example: true },
                    data: { $ref: '#/components/schemas/AttachmentModel' },
                  },
                },
              },
            },
          },
        },
      },
    },
    '/attachments/{id}/download': {
      get: {
        tags: ['Attachments'],
        summary: 'تنزيل مرفق محمي من المخزن الخاص',
        parameters: [{ name: 'id', in: 'path', required: true, schema: { type: 'integer' } }],
        responses: { '200': { description: 'Attachment stream' } },
      },
    },
    '/journals/daily': {
      get: {
        tags: ['Journals'],
        summary: 'اليومية حسب التاريخ مع رصيد العهدة وتسوية الشيكات وفلاتر البحث',
        parameters: [
          { name: 'date', in: 'query', schema: { type: 'string', format: 'date' } },
          { name: 'fromDate', in: 'query', schema: { type: 'string', format: 'date' } },
          { name: 'toDate', in: 'query', schema: { type: 'string', format: 'date' } },
          { name: 'projectId', in: 'query', schema: { type: 'integer' } },
          { name: 'contractorId', in: 'query', schema: { type: 'integer' } },
          { name: 'bankAccountId', in: 'query', schema: { type: 'integer' } },
          { name: 'paymentMethod', in: 'query', schema: { type: 'string', enum: ['cash', 'bank_transfer', 'cheque'] } },
          { name: 'direction', in: 'query', schema: { type: 'string', enum: ['receipt', 'disbursement'] } },
        ],
        responses: { '200': { description: 'Daily journal' } },
      },
    },
    '/reports/projects/{id}/pnl': {
      get: {
        tags: ['Reports'],
        summary: 'تقرير ربح أو خسارة المشروع حتى تاريخ محدد مع ملخص التحصيل والدفع وحسابات المقاولين',
        parameters: [
          { name: 'id', in: 'path', required: true, schema: { type: 'integer' } },
          { name: 'asOfDate', in: 'query', schema: { type: 'string', format: 'date' } },
        ],
        responses: {
          '200': {
            description: 'Project P&L report',
            content: {
              'application/json': { schema: { $ref: '#/components/schemas/ProjectPnlResponse' } },
            },
          },
        },
      },
    },
    '/reports/projects/{id}/pnl/excel': {
      get: {
        tags: ['Reports'],
        summary: 'تصدير تقرير ربح وخسارة المشروع إلى ملف Excel (.xlsx) بثلاث أوراق عربية RTL',
        parameters: [
          { name: 'id', in: 'path', required: true, schema: { type: 'integer' } },
          { name: 'asOfDate', in: 'query', schema: { type: 'string', format: 'date' } },
        ],
        responses: {
          '200': {
            description: 'XLSX workbook',
            content: {
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': {
                schema: { type: 'string', format: 'binary' },
              },
            },
          },
        },
      },
    },
    '/reports/expenses': {
      get: {
        tags: ['Reports'],
        summary: 'تقرير المصروفات المؤكدة (بيانات JSON) مع فلاتر المشروع أو مصاريف المكتب العامة والفترة وطريقة الدفع',
        parameters: [
          { name: 'fromDate', in: 'query', schema: { type: 'string', format: 'date' } },
          { name: 'toDate', in: 'query', schema: { type: 'string', format: 'date' } },
          { name: 'projectId', in: 'query', schema: { type: 'integer' } },
          { name: 'costCenterCode', in: 'query', schema: { type: 'string' } },
          { name: 'expenseCategoryId', in: 'query', schema: { type: 'integer' } },
          { name: 'paymentMethod', in: 'query', schema: { type: 'string', enum: ['cash', 'bank_transfer', 'cheque'] } },
          { name: 'generalOnly', in: 'query', schema: { type: 'boolean' } },
        ],
        responses: { '200': { description: 'Expenses report JSON' } },
      },
    },
    '/reports/expenses/excel': {
      get: {
        tags: ['Reports'],
        summary: 'تصدير تقرير المصروفات المؤكدة إلى ملف Excel (.xlsx) عربي RTL',
        parameters: [
          { name: 'fromDate', in: 'query', schema: { type: 'string', format: 'date' } },
          { name: 'toDate', in: 'query', schema: { type: 'string', format: 'date' } },
          { name: 'projectId', in: 'query', schema: { type: 'integer' } },
          { name: 'costCenterCode', in: 'query', schema: { type: 'string' } },
          { name: 'expenseCategoryId', in: 'query', schema: { type: 'integer' } },
          { name: 'paymentMethod', in: 'query', schema: { type: 'string', enum: ['cash', 'bank_transfer', 'cheque'] } },
          { name: 'generalOnly', in: 'query', schema: { type: 'boolean' } },
        ],
        responses: {
          '200': {
            description: 'XLSX workbook',
            content: {
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': {
                schema: { type: 'string', format: 'binary' },
              },
            },
          },
        },
      },
    },
  },
};
