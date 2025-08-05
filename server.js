const express = require('express');
const mongoose = require('mongoose');
const bcrypt = require('bcrypt');
const jwt = require('jsonwebtoken');
const multer = require('multer');
const path = require('path');
const fs = require('fs');
const cors = require('cors');
const { v4: uuidv4 } = require('uuid');
const rateLimit = require('express-rate-limit');
const csv = require('csv-parser'); // Added for CSV parsing

const app = express();
const PORT = process.env.PORT || 3000;
const JWT_SECRET = process.env.JWT_SECRET || 'afcc775297e9514ae17592922aa487c6e3fcf3705e9c04a535c9836ba7ed92f2'; // Replace with secure value
const ADMIN_PASSCODE = process.env.ADMIN_PASSCODE || 'TAP2024AMBASSADOR';
const MONGODB_URI = process.env.MONGODB_URI || 'mongodb+srv://kasinathkv6:PIFdaryLVDK2E7Sx@campuschamp.h4nctan.mongodb.net/?retryWrites=true&w=majority&appName=campusChamp';

// Rate limiting
const limiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15 minutes
  max: 200, // Increased to 200 requests
  message: 'Too many requests from this IP, please try again later.',
  standardHeaders: true,
  legacyHeaders: false,
});

// Middleware
app.use(limiter);
app.use(cors());
app.use(express.json({ limit: '10mb' }));
app.use(express.urlencoded({ extended: true, limit: '10mb' }));
app.use('/uploads', express.static('uploads'));

// Create uploads directory asynchronously
if (!fs.existsSync('uploads')) {
  fs.mkdir('uploads', { recursive: true }, (err) => {
    if (err && err.code !== 'EEXIST') {
      console.error('Error creating uploads directory:', err);
    } else {
      console.log('Uploads directory created successfully');
    }
  });
}

// MongoDB Connection with retry options
mongoose.connect(MONGODB_URI, {
  serverSelectionTimeoutMS: 5000,
  heartbeatFrequencyMS: 10000,
  autoIndex: true,
  maxPoolSize: 10,
}).catch(err => console.error('Initial MongoDB connection error:', err));

const db = mongoose.connection;

db.on('error', (error) => {
  console.error('MongoDB connection error:', error);
  process.exit(1);
});

db.once('open', () => {
  console.log('Connected to MongoDB successfully');
});

db.on('disconnected', () => {
  console.log('MongoDB disconnected');
});

// Graceful shutdown
process.on('SIGINT', async () => {
  await mongoose.connection.close();
  console.log('MongoDB connection closed.');
  process.exit(0);
});

// Input validation helper
const validateEmail = (email) => {
  const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
  return emailRegex.test(email);
};

const validatePhoneNumber = (phone) => {
  const phoneRegex = /^[0-9]{10}$/;
  return phoneRegex.test(phone);
};

// User Schema with indexes
const userSchema = new mongoose.Schema({
  name: { 
    type: String, 
    required: true,
    trim: true,
    minlength: 2,
    maxlength: 50
  },
  email: { 
    type: String, 
    required: true, 
    unique: true,
    lowercase: true,
    trim: true,
    validate: {
      validator: validateEmail,
      message: 'Please provide a valid email address'
    }
  },
  password: { 
    type: String, 
    required: true,
    minlength: 6
  },
  college: { 
    type: String, 
    required: true,
    trim: true,
    maxlength: 100
  },
  district: { // Added district field
    type: String,
    required: true,
    trim: true,
    maxlength: 100
  },
  phoneNumber: { 
    type: String, 
    required: true,
    validate: {
      validator: validatePhoneNumber,
      message: 'Please provide a valid 10-digit phone number'
    }
  },
  totalXP: { type: Number, default: 0 },
  level: { type: Number, default: 1 },
  qrCodes: [{
    qrId: String,
    scansCount: { type: Number, default: 0 },
    createdAt: { type: Date, default: Date.now }
  }],
  completedMissions: [{
    missionId: String,
    xpEarned: Number,
    completedAt: Date,
    status: { type: String, enum: ['pending', 'approved', 'rejected'], default: 'pending' }
  }],
  createdAt: { type: Date, default: Date.now }
});
userSchema.index({ email: 1 }, { unique: true });
userSchema.index({ phoneNumber: 1 }, { unique: true });
userSchema.index({ totalXP: -1, createdAt: 1 });

// Mission Submission Schema with indexes
const missionSubmissionSchema = new mongoose.Schema({
  userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  missionId: { type: String, required: true },
  missionTitle: { type: String, required: true },
  submissionData: {
    images: [String],
    description: { type: String, maxlength: 1000 },
    additionalInfo: Object
  },
  status: { type: String, enum: ['pending', 'approved', 'rejected'], default: 'pending' },
  adminFeedback: { type: String, maxlength: 500 },
  xpAwarded: { type: Number, default: 0 },
  submittedAt: { type: Date, default: Date.now },
  reviewedAt: Date
});
missionSubmissionSchema.index({ status: 1, submittedAt: -1 });
missionSubmissionSchema.index({ userId: 1 });

// QR Scan Schema with indexes
const qrScanSchema = new mongoose.Schema({
  qrId: { type: String, required: true },
  userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  scannedAt: { type: Date, default: Date.now },
  ipAddress: String,
  userAgent: String
});
qrScanSchema.index({ qrId: 1, userId: 1 });

const User = mongoose.model('User', userSchema);
const MissionSubmission = mongoose.model('MissionSubmission', missionSubmissionSchema);
const QRScan = mongoose.model('QRScan', qrScanSchema);

// Multer configuration for images
const imageStorage = multer.diskStorage({
  destination: (req, file, cb) => {
    cb(null, 'uploads/');
  },
  filename: (req, file, cb) => {
    const uniqueSuffix = Date.now() + '-' + Math.round(Math.random() * 1E9);
    cb(null, uniqueSuffix + path.extname(file.originalname));
  }
});

const imageUpload = multer({
  storage: imageStorage,
  limits: { 
    fileSize: 10 * 1024 * 1024, // 10MB per file
    files: 5,
    totalSize: 20 * 1024 * 1024 // 20MB total
  },
  fileFilter: (req, file, cb) => {
    const allowedTypes = ['image/jpeg', 'image/jpg', 'image/png', 'image/gif', 'image/webp'];
    if (allowedTypes.includes(file.mimetype)) {
      cb(null, true);
    } else {
      cb(new Error('Only image files (JPEG, PNG, GIF, WebP) are allowed!'), false);
    }
  }
}).array('images', 5);

// Multer configuration for CSV files
const csvStorage = multer.diskStorage({
  destination: (req, file, cb) => {
    cb(null, 'uploads/');
  },
  filename: (req, file, cb) => {
    const uniqueSuffix = Date.now() + '-' + Math.round(Math.random() * 1E9);
    cb(null, uniqueSuffix + '.csv');
  }
});

const csvUpload = multer({
  storage: csvStorage,
  limits: { 
    fileSize: 5 * 1024 * 1024 // 5MB for CSV files
  },
  fileFilter: (req, file, cb) => {
    if (file.mimetype === 'text/csv') {
      cb(null, true);
    } else {
      cb(new Error('Only CSV files are allowed!'), false);
    }
  }
}).single('csvFile');

// Mission definitions
const missions = [
  {
    id: 'mission1',
    title: 'QR Code Ninja',
    description: 'Place TAP QR Code Posters in high-traffic hotspots',
    xp: 50,
    requirements: ['Upload photos of QR placements', 'Minimum 5 locations']
  },
  {
    id: 'mission2',
    title: 'WhatsApp Wave',
    description: 'Create and manage TAP WhatsApp group',
    xp: 80,
    requirements: ['Create WhatsApp group', 'Add 100+ students', 'Screenshot proof']
  },
  {
    id: 'mission3',
    title: 'Classroom Drop Blitz',
    description: 'Pitch TAP in classrooms',
    xp: 75,
    requirements: ['Visit 3+ classrooms', 'Record student registrations']
  },
  {
    id: 'mission4',
    title: 'Build the TAP Wall',
    description: 'Create TAP notice board',
    xp: 100,
    requirements: ['Setup notice board', 'Weekly content updates']
  },
  {
    id: 'mission5',
    title: 'TAP Reel Star',
    description: 'Create Instagram Reel',
    xp: 50,
    requirements: ['Create 60-second reel', 'Use hashtags', 'Tag account']
  },
  {
    id: 'mission6',
    title: 'Buzz Meter Challenge',
    description: 'Reach 100+ students in 2 weeks',
    xp: 150,
    requirements: ['Track registrations', 'Document outreach activities']
  }
];

// Authentication middleware
const authenticateToken = (req, res, next) => {
  const authHeader = req.headers['authorization'];
  const token = authHeader && authHeader.split(' ')[1];

  if (!token) {
    return res.status(401).json({ error: 'Access token required' });
  }

  jwt.verify(token, JWT_SECRET, (err, user) => {
    if (err) {
      return res.status(403).json({ error: 'Invalid or expired token' });
    }
    req.user = user;
    next();
  });
};

// Admin middleware
const requireAdmin = (req, res, next) => {
  if (!req.user.isAdmin) {
    return res.status(403).json({ error: 'Admin access required' });
  }
  next();
};

// Routes

// Health check
app.get('/api/health', (req, res) => {
  res.json({ 
    status: 'OK', 
    timestamp: new Date().toISOString(),
    uptime: process.uptime()
  });
});

// User Registration
app.post('/api/register', async (req, res) => {
  try {
    const { name, email, password, college, district, phoneNumber } = req.body;
    
    // Validation
    if (!name || !email || !password || !college || !district || !phoneNumber) {
      return res.status(400).json({ error: 'All fields are required' });
    }
    
    if (!validateEmail(email)) {
      return res.status(400).json({ error: 'Please provide a valid email address' });
    }
    
    if (!validatePhoneNumber(phoneNumber)) {
      return res.status(400).json({ error: 'Please provide a valid 10-digit phone number' });
    }
    
    if (password.length < 6) {
      return res.status(400).json({ error: 'Password must be at least 6 characters long' });
    }
    
    // Check for existing user
    const existingUser = await User.findOne({ 
      $or: [
        { email: email.toLowerCase() },
        { phoneNumber: phoneNumber }
      ]
    });
    
    if (existingUser) {
      if (existingUser.email === email.toLowerCase()) {
        return res.status(400).json({ error: 'Email already exists' });
      }
      if (existingUser.phoneNumber === phoneNumber) {
        return res.status(400).json({ error: 'Phone number already exists' });
      }
    }
    
    // Hash password
    const hashedPassword = await bcrypt.hash(password, 12);
    
    // Create user
    const user = new User({
      name: name.trim(),
      email: email.toLowerCase().trim(),
      password: hashedPassword,
      college: college.trim(),
      district: district.trim(),
      phoneNumber: phoneNumber
    });
    
    await user.save();
    
    // Generate token
    const token = jwt.sign({ userId: user._id }, JWT_SECRET, { expiresIn: '7d' });
    
    res.status(201).json({
      message: 'Registration successful',
      token,
      user: {
        id: user._id,
        name: user.name,
        email: user.email,
        college: user.college,
        district: user.district,
        totalXP: user.totalXP,
        level: user.level
      }
    });
  } catch (error) {
    console.error('Registration error:', error);
    if (error.code === 11000) {
      const field = Object.keys(error.keyValue)[0];
      return res.status(400).json({ error: `${field} already exists` });
    }
    res.status(500).json({ error: 'Internal server error' });
  }
});

// User Login
app.post('/api/login', async (req, res) => {
  try {
    const { email, password } = req.body;
    
    if (!email || !password) {
      return res.status(400).json({ error: 'Email and password are required' });
    }
    
    if (!validateEmail(email)) {
      return res.status(400).json({ error: 'Please provide a valid email address' });
    }
    
    const user = await User.findOne({ email: email.toLowerCase() });
    if (!user) {
      return res.status(400).json({ error: 'Invalid credentials' });
    }
    
    const isValidPassword = await bcrypt.compare(password, user.password);
    if (!isValidPassword) {
      return res.status(400).json({ error: 'Invalid credentials' });
    }
    
    const token = jwt.sign({ userId: user._id }, JWT_SECRET, { expiresIn: '7d' });
    
    res.json({
      message: 'Login successful',
      token,
      user: {
        id: user._id,
        name: user.name,
        email: user.email,
        college: user.college,
        district: user.district,
        totalXP: user.totalXP,
        level: user.level
      }
    });
  } catch (error) {
    console.error('Login error:', error);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// Admin Login
app.post('/api/admin/login', async (req, res) => {
  try {
    const { passcode } = req.body;
    
    if (!passcode) {
      return res.status(400).json({ error: 'Passcode is required' });
    }
    
    if (passcode !== ADMIN_PASSCODE) {
      return res.status(400).json({ error: 'Invalid admin passcode' });
    }
    
    const token = jwt.sign({ isAdmin: true, adminId: 'admin_001' }, JWT_SECRET, { expiresIn: '7d' });
    
    res.json({
      message: 'Admin login successful',
      token,
      isAdmin: true
    });
  } catch (error) {
    console.error('Admin login error:', error);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// Get user profile
app.get('/api/profile', authenticateToken, async (req, res) => {
  try {
    const user = await User.findById(req.user.userId).select('-password');
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }
    res.json(user);
  } catch (error) {
    console.error('Profile error:', error);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// Update user profile
app.put('/api/profile/update', authenticateToken, async (req, res) => {
  try {
    const { name, college, phoneNumber, district } = req.body;

    if (!name || !college || !phoneNumber || !district) {
      return res.status(400).json({ error: 'All fields are required' });
    }

    if (!validatePhoneNumber(phoneNumber)) {
      return res.status(400).json({ error: 'Please provide a valid 10-digit phone number' });
    }

    const user = await User.findById(req.user.userId);
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    // Check for duplicate phone number (excluding current user)
    const existingPhone = await User.findOne({ phoneNumber, _id: { $ne: user._id } });
    if (existingPhone) {
      return res.status(400).json({ error: 'Phone number already in use' });
    }

    user.name = name.trim();
    user.college = college.trim();
    user.phoneNumber = phoneNumber;
    user.district = district.trim();

    await user.save();

    res.json({
      message: 'Profile updated successfully',
      user: {
        id: user._id,
        name: user.name,
        email: user.email,
        college: user.college,
        district: user.district,
        totalXP: user.totalXP,
        level: user.level
      }
    });
  } catch (error) {
    console.error('Profile update error:', error);
    if (error.code === 11000) {
      return res.status(400).json({ error: 'Phone number already exists' });
    }
    res.status(500).json({ error: 'Internal server error' });
  }
});

// Admin Upload Students via CSV
app.post('/api/admin/upload-students', authenticateToken, requireAdmin, csvUpload, async (req, res) => {
  try {
    if (!req.file) {
      return res.status(400).json({ error: 'CSV file is required' });
    }

    const results = [];
    const errors = [];
    let processed = 0;
    const totalRows = fs.readFileSync(req.file.path).toString().split('\n').length - 1; // Estimate rows

    fs.createReadStream(req.file.path)
      .pipe(csv(['name', 'email', 'district', 'password']))
      .on('data', async (row) => {
        try {
          // Validate row data
          if (!row.name || !row.email || !row.district || !row.password) {
            errors.push(`Row ${processed + 1}: Missing required fields`);
            return;
          }

          if (!validateEmail(row.email)) {
            errors.push(`Row ${processed + 1}: Invalid email format (${row.email})`);
            return;
          }

          if (row.password.length < 6) {
            errors.push(`Row ${processed + 1}: Password must be at least 6 characters long (${row.email})`);
            return;
          }

          // Check for existing user
          const existingUser = await User.findOne({ email: row.email.toLowerCase() });
          if (existingUser) {
            errors.push(`Row ${processed + 1}: Email already exists (${row.email})`);
            return;
          }

          const hashedPassword = await bcrypt.hash(row.password, 12);

          const user = new User({
            name: row.name.trim(),
            email: row.email.toLowerCase().trim(),
            password: hashedPassword,
            college: 'Not specified', // Default college, can be updated later
            district: row.district.trim(),
            phoneNumber: '0000000000' // Default phone number, can be updated later
          });

          await user.save();
          results.push({ email: row.email, status: 'Registered' });
        } catch (error) {
          errors.push(`Row ${processed + 1}: ${error.message} (${row.email})`);
        } finally {
          processed++;
          if (processed === totalRows) {
            // Clean up the uploaded file
            fs.unlink(req.file.path, (err) => {
              if (err) console.warn(`Failed to delete CSV file: ${err.message}`);
            });

            res.json({
              message: 'CSV processing completed',
              successful: results,
              errors,
              totalProcessed: processed,
              totalSuccessful: results.length,
              totalErrors: errors.length
            });
          }
        }
      })
      .on('error', (error) => {
        console.error('CSV parsing error:', error);
        fs.unlink(req.file.path, (err) => {
          if (err) console.warn(`Failed to delete CSV file: ${err.message}`);
        });
        res.status(500).json({ error: 'Error processing CSV file' });
      });
  } catch (error) {
    console.error('CSV upload error:', error);
    if (req.file) {
      fs.unlink(req.file.path, (err) => {
        if (err) console.warn(`Failed to delete CSV file: ${err.message}`);
      });
    }
    res.status(500).json({ error: 'Internal server error' });
  }
});

// Get missions
app.get('/api/missions', authenticateToken, async (req, res) => {
  try {
    const user = await User.findById(req.user.userId);
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }
    
    const userMissions = missions.map(mission => {
      const completed = user.completedMissions.find(cm => cm.missionId === mission.id);
      return {
        ...mission,
        completed: completed ? completed.status : 'not_started',
        xpEarned: completed ? completed.xpEarned : 0
      };
    });
    res.json(userMissions);
  } catch (error) {
    console.error('Missions error:', error);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// Submit mission
app.post('/api/missions/:missionId/submit', authenticateToken, imageUpload, async (req, res) => {
  try {
    const { missionId } = req.params;
    const { description, additionalInfo } = req.body;
    
    const mission = missions.find(m => m.id === missionId);
    if (!mission) {
      return res.status(404).json({ error: 'Mission not found' });
    }
    
    const user = await User.findById(req.user.userId);
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }
    
    const existingSubmission = await MissionSubmission.findOne({
      userId: req.user.userId,
      missionId: missionId
    });
    
    if (existingSubmission) {
      return res.status(400).json({ error: 'Mission already submitted' });
    }
    
    if (!description || description.trim().length === 0) {
      return res.status(400).json({ error: 'Description is required' });
    }
    
    const imagePaths = req.files ? req.files.map(file => file.filename) : [];
    
    const submission = new MissionSubmission({
      userId: req.user.userId,
      missionId: missionId,
      missionTitle: mission.title,
      submissionData: {
        images: imagePaths,
        description: description.trim(),
        additionalInfo: additionalInfo ? JSON.parse(additionalInfo) : {}
      }
    });
    
    await submission.save();
    
    res.json({
      message: 'Mission submitted successfully',
      submission: {
        id: submission._id,
        status: submission.status,
        submittedAt: submission.submittedAt
      }
    });
  } catch (error) {
    console.error('Mission submission error:', error);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// Generate QR Code
app.post('/api/qr/generate', authenticateToken, async (req, res) => {
  try {
    const { formUrl } = req.body;
    console.log('QR Generate Request:', { formUrl });

    if (!formUrl) {
      return res.status(400).json({ error: 'Form URL is required' });
    }

    try {
      const parsedUrl = new URL(formUrl);
      if (!['http:', 'https:'].includes(parsedUrl.protocol)) {
        return res.status(400).json({ error: 'URL must use http or https protocol' });
      }
    } catch (e) {
      return res.status(400).json({ error: 'Invalid URL format' });
    }

    const qrId = uuidv4();

    const user = await User.findById(req.user.userId);
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    user.qrCodes.push({ qrId, scansCount: 0 });
    await user.save();

    const qrUrl = `${req.protocol}://${req.get('host')}/api/qr/scan/${qrId}?redirect=${encodeURIComponent(formUrl)}`;

    res.json({
      qrId,
      qrUrl,
      message: 'QR code generated successfully'
    });
  } catch (error) {
    console.error('QR generation error:', error);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// Handle QR Code Scans
app.get('/api/qr/scan/:qrId', async (req, res) => {
  try {
    const { qrId } = req.params;
    const { redirect } = req.query;
    console.log('QR Scan Request:', { qrId, redirect });

    const uuidRegex = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
    if (!qrId || !uuidRegex.test(qrId)) {
      return res.status(400).json({ error: 'Invalid QR ID format' });
    }

    const user = await User.findOne({ 'qrCodes.qrId': qrId });
    if (!user) {
      return res.status(404).json({ error: 'QR code not found' });
    }

    const scan = new QRScan({
      qrId,
      userId: user._id,
      ipAddress: req.ip,
      userAgent: req.get('User-Agent')
    });
    await scan.save();

    const qrCode = user.qrCodes.find(qr => qr.qrId === qrId);
    if (qrCode) {
      qrCode.scansCount++;
      await user.save();
    }

    if (redirect) {
      try {
        const parsedUrl = new URL(redirect);
        if (parsedUrl.origin === new URL(req.get('origin') || 'http://localhost').origin) {
          res.redirect(redirect);
        } else {
          res.status(400).json({ error: 'Invalid redirect URL' });
        }
      } catch (e) {
        res.status(400).json({ error: 'Invalid redirect URL format' });
      }
    } else {
      res.json({ message: 'Scan recorded successfully' });
    }
  } catch (error) {
    console.error('QR scan error:', error);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// Get leaderboard
app.get('/api/leaderboard', authenticateToken, async (req, res) => {
  try {
    const page = parseInt(req.query.page) || 1;
    const limit = parseInt(req.query.limit) || 50;
    const skip = (page - 1) * limit;
    
    const users = await User.find({})
      .select('name college totalXP level qrCodes')
      .sort({ totalXP: -1, createdAt: 1 })
      .skip(skip)
      .limit(limit);
    
    const totalUsers = await User.countDocuments();
    
    const leaderboard = users.map((user, index) => ({
      rank: skip + index + 1,
      name: user.name,
      college: user.college,
      totalXP: user.totalXP,
      level: user.level,
      totalScans: user.qrCodes.reduce((sum, qr) => sum + qr.scansCount, 0)
    }));
    
    res.json({
      leaderboard,
      pagination: {
        currentPage: page,
        totalPages: Math.ceil(totalUsers / limit),
        totalUsers,
        hasNext: page < Math.ceil(totalUsers / limit),
        hasPrev: page > 1
      }
    });
  } catch (error) {
    console.error('Leaderboard error:', error);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// Admin Routes

// Get all pending submissions
app.get('/api/admin/submissions', authenticateToken, requireAdmin, async (req, res) => {
  try {
    const status = req.query.status || 'all';
    const page = parseInt(req.query.page) || 1;
    const limit = parseInt(req.query.limit) || 20;
    const skip = (page - 1) * limit;
    
    let filter = {};
    if (status !== 'all') {
      filter.status = status;
    }
    
    const submissions = await MissionSubmission.find(filter)
      .populate('userId', 'name email college')
      .sort({ submittedAt: -1 })
      .skip(skip)
      .limit(limit);
    
    const totalSubmissions = await MissionSubmission.countDocuments(filter);
    
    res.json({
      submissions,
      pagination: {
        currentPage: page,
        totalPages: Math.ceil(totalSubmissions / limit),
        totalSubmissions,
        hasNext: page < Math.ceil(totalSubmissions / limit),
        hasPrev: page > 1
      }
    });
  } catch (error) {
    console.error('Admin submissions error:', error);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// Approve/Reject submission
app.post('/api/admin/submissions/:submissionId/review', authenticateToken, requireAdmin, async (req, res) => {
  try {
    const { submissionId } = req.params;
    const { status, feedback, xpAwarded } = req.body;
    
    if (!['approved', 'rejected'].includes(status)) {
      return res.status(400).json({ error: 'Status must be either approved or rejected' });
    }
    
    const submission = await MissionSubmission.findById(submissionId);
    if (!submission) {
      return res.status(404).json({ error: 'Submission not found' });
    }
    
    if (submission.status !== 'pending') {
      return res.status(400).json({ error: 'Submission has already been reviewed' });
    }
    
    submission.status = status;
    submission.adminFeedback = feedback || '';
    submission.xpAwarded = status === 'approved' ? (xpAwarded || 50) : 0; // Default 50 XP for approved
    submission.reviewedAt = new Date();
    
    await submission.save();
    
    const user = await User.findById(submission.userId);
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }
    
    if (status === 'approved') {
      user.completedMissions.push({
        missionId: submission.missionId,
        xpEarned: submission.xpAwarded,
        completedAt: new Date(),
        status: 'approved'
      });
      
      user.totalXP += submission.xpAwarded;
      user.level = Math.floor(user.totalXP / 100) + 1;
      
      await user.save();
    }
    
    res.json({
      message: 'Submission reviewed successfully',
      submission: {
        id: submission._id,
        status: submission.status,
        xpAwarded: submission.xpAwarded,
        reviewedAt: submission.reviewedAt
      }
    });
  } catch (error) {
    console.error('Admin review error:', error);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// Get all users (Admin)
app.get('/api/admin/users', authenticateToken, requireAdmin, async (req, res) => {
  try {
    const page = parseInt(req.query.page) || 1;
    const limit = parseInt(req.query.limit) || 20;
    const skip = (page - 1) * limit;
    const search = req.query.search || '';
    
    let filter = {};
    if (search) {
      filter.$or = [
        { name: { $regex: search, $options: 'i' } },
        { email: { $regex: search, $options: 'i' } },
        { college: { $regex: search, $options: 'i' } }
      ];
    }
    
    const users = await User.find(filter)
      .select('-password')
      .sort({ createdAt: -1 })
      .skip(skip)
      .limit(limit);
    
    const totalUsers = await User.countDocuments(filter);
    
    res.json({
      users,
      pagination: {
        currentPage: page,
        totalPages: Math.ceil(totalUsers / limit),
        totalUsers,
        hasNext: page < Math.ceil(totalUsers / limit),
        hasPrev: page > 1
      }
    });
  } catch (error) {
    console.error('Admin users error:', error);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// Delete user (Admin)
app.delete('/api/admin/users/:userId', authenticateToken, requireAdmin, async (req, res) => {
  try {
    const { userId } = req.params;
    
    const user = await User.findById(userId);
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }
    
    await MissionSubmission.deleteMany({ userId });
    await QRScan.deleteMany({ userId });
    
    const submissions = await MissionSubmission.find({ userId });
    for (const submission of submissions) {
      if (submission.submissionData.images) {
        for (const image of submission.submissionData.images) {
          const imagePath = path.join(__dirname, 'uploads', image);
          if (fs.existsSync(imagePath)) {
            try {
              fs.unlinkSync(imagePath);
            } catch (err) {
              console.warn(`Failed to delete image ${image}: ${err.message}`);
            }
          }
        }
      }
    }
    
    await User.findByIdAndDelete(userId);
    
    res.json({ message: 'User and associated data deleted successfully' });
  } catch (error) {
    console.error('Admin delete user error:', error);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// Get dashboard stats
app.get('/api/admin/stats', authenticateToken, requireAdmin, async (req, res) => {
  try {
    const totalUsers = await User.countDocuments();
    const pendingSubmissions = await MissionSubmission.countDocuments({ status: 'pending' });
    const approvedSubmissions = await MissionSubmission.countDocuments({ status: 'approved' });
    const rejectedSubmissions = await MissionSubmission.countDocuments({ status: 'rejected' });
    const totalSubmissions = await MissionSubmission.countDocuments();
    const totalScans = await QRScan.countDocuments();
    
    const recentUsers = await User.find({})
      .sort({ createdAt: -1 })
      .limit(5)
      .select('name email college createdAt');
    
    const recentSubmissions = await MissionSubmission.find({})
      .populate('userId', 'name email')
      .sort({ submittedAt: -1 })
      .limit(5)
      .select('missionTitle status submittedAt userId');
    
    res.json({
      totalUsers,
      pendingSubmissions,
      approvedSubmissions,
      rejectedSubmissions,
      totalSubmissions,
      totalScans,
      recentUsers,
      recentSubmissions
    });
  } catch (error) {
    console.error('Admin stats error:', error);
    res.status(500).json({ error: 'Internal server error' });
  }
});

// 404 handler
app.use('*', (req, res) => {
  res.status(404).json({ error: 'Route not found' });
});

// Error handling middleware
app.use((error, req, res, next) => {
  console.error('Error:', error);
  
  if (error instanceof multer.MulterError) {
    if (error.code === 'LIMIT_FILE_SIZE') {
      return res.status(400).json({ error: 'File too large. Maximum size is 10MB for images, 5MB for CSV.' });
    }
    if (error.code === 'LIMIT_FILE_COUNT') {
      return res.status(400).json({ error: 'Too many files. Maximum 5 files allowed.' });
    }
    if (error.code === 'LIMIT_UNEXPECTED_FILE') {
      return res.status(400).json({ error: 'Unexpected file field.' });
    }
    if (error.code === 'LIMIT_TOTAL_SIZE') {
      return res.status(400).json({ error: 'Total upload size exceeded. Maximum 20MB allowed.' });
    }
    return res.status(400).json({ error: 'File upload error: ' + error.message });
  }
  
  if (error.name === 'ValidationError') {
    const messages = Object.values(error.errors).map(err => err.message);
    return res.status(400).json({ error: messages.join(', ') });
  }
  
  if (error.code === 11000) {
    const field = Object.keys(error.keyValue)[0];
    return res.status(400).json({ error: `${field} already exists` });
  }
  
  if (error.name === 'JsonWebTokenError') {
    return res.status(401).json({ error: 'Invalid token' });
  }
  
  if (error.name === 'TokenExpiredError') {
    return res.status(401).json({ error: 'Token expired' });
  }
  
  res.status(error.status || 500).json({
    error: error.message || 'Internal server error'
  });
});

// Start server
app.listen(PORT, () => {
  console.log(`🚀 Server running on port ${PORT}`);
  console.log(`📱 Environment: ${process.env.NODE_ENV || 'development'}`);
  console.log(`🔗 API Base URL: http://localhost:${PORT}/api`);
});

module.exports = app;
